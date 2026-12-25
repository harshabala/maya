import Foundation
import Observation

public enum SidebarItem: String, CaseIterable, Identifiable, Sendable {
    case overview = "Overview"
    case health = "Health"
    case insights = "Insights"
    case liveData = "Live Data"
    case faults = "Faults"
    case diagnostics = "Diagnostics"
    case twin = "Twin"
    case observability = "Observability"
    case modules = "Modules"
    /// What Maya will do once its data exists. One page instead of several empty ones.
    case planned = "Planned"
    case replay = "Replay Lab"
    case settings = "Settings"

    public var id: String { rawValue }
}

public enum ConnectionKind: String, Sendable {
    case adapterDisconnected = "Adapter disconnected"
    case adapterConnectedBusInactive = "Adapter connected / bus inactive"
    case canActiveObserver = "CAN active / observer"
    case replay = "Replay / simulator"
}

public struct FrameRow: Identifiable, Hashable, Sendable {
    /// Position in the capture; unique within one frame list (timestamps can repeat).
    public var id: Int
    public var timestampNs: UInt64
    public var arbitrationId: String
    public var dlc: UInt8
    public var dataHex: String
    public var direction: String

    public init(id: Int, timestampNs: UInt64, arbitrationId: String, dlc: UInt8, dataHex: String, direction: String) {
        self.id = id
        self.timestampNs = timestampNs
        self.arbitrationId = arbitrationId
        self.dlc = dlc
        self.dataHex = dataHex
        self.direction = direction
    }
}

public struct CopilotMessage: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let sender: String
    public let text: String
    public let timestamp: String

    public init(id: UUID = UUID(), sender: String, text: String, timestamp: String) {
        self.id = id
        self.sender = sender
        self.text = text
        self.timestamp = timestamp
    }
}

/// Where the app finds the repo (fixtures, packs) and the `maya-daemon` binary.
public enum CoreLocator {
    /// `MAYA_ROOT`, else the checkout this file was compiled from.
    public static func repoRoot(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        if let root = environment["MAYA_ROOT"], !root.isEmpty {
            return URL(fileURLWithPath: root)
        }
        if let res = Bundle.main.resourceURL, FileManager.default.fileExists(atPath: res.appendingPathComponent("fixtures").path) {
            return res
        }
        // Sources/MayaKit/AppModel.swift -> apps/macos -> repo root
        return URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // MayaKit
            .deletingLastPathComponent() // Sources
            .deletingLastPathComponent() // macos
            .deletingLastPathComponent() // apps
            .deletingLastPathComponent() // repo root
    }

    /// `MAYA_DAEMON`, then a `maya-daemon` next to the app executable, then the cargo build output.
    public static func daemonBinary(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        repoRoot: URL
    ) -> URL? {
        let fm = FileManager.default
        var candidates: [URL] = []
        if let path = environment["MAYA_DAEMON"], !path.isEmpty {
            candidates.append(URL(fileURLWithPath: path))
        }
        if let exe = Bundle.main.executableURL {
            candidates.append(exe.deletingLastPathComponent().appendingPathComponent("maya-daemon"))
        }
        if let explicit = candidates.first(where: { fm.isExecutableFile(atPath: $0.path) }) {
            return explicit
        }
        // In a checkout, prefer whichever build is newest: a stale release binary must
        // not shadow a fresh debug build (it would lack newer RPC methods).
        let builds = ["release", "debug"]
            .map { repoRoot.appendingPathComponent("core/target/\($0)/maya-daemon") }
            .filter { fm.isExecutableFile(atPath: $0.path) }
        return builds.max { modified($0) < modified($1) }
    }

    private static func modified(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }
}

@MainActor
@Observable
public final class AppModel {
    public var selection: SidebarItem = .overview
    public var writeCapable: Bool = false
    public var transmitting: Bool = false
    public var connection: ConnectionKind = .adapterDisconnected
    public var connectedSubtitle: String = "Not connected"
    public var lastSessionSummary: String = "No capture yet"
    public var frameCount: UInt64 = 0
    public var frames: [FrameRow] = [] {
        didSet {
            busLanes = BusActivity.lanes(frames)
            distinctIdsCount = BusActivity.distinctIds(frames)
        }
    }
    public var fixtures: [String] = []
    public var sessions: [SessionSummary] = []
    public var ipcState: CoreIpcState = .disconnected
    public var coreVersion: String?
    public var lastError: String?
    public var busy: Bool = false
    /// Rows shown in Live Data after a load. The core keeps the full capture.
    public let frameLimit = 1000

    /// Shown for every signal that is not decoded from the loaded frames.
    public static let signalPackReason = "Not decoded yet: needs a vehicle signal pack"
    /// A profile field the core returned as null.
    public static let profileMissing = "Not in vehicle profile"
    /// Shown before the user has asked anything.
    public static let observingIntroduction = "Answering questions needs Claude and Gemini connected. Until then, I can show you what I hear."
    /// The only assistant reply until a real assistant exists.
    public static let honestAssistantReply = "I can't answer that yet. Answering needs Claude and Gemini connected."

    public var batteryVoltage: Reading = .unavailable(AppModel.signalPackReason, unit: "V")
    public var coolantTemp: Reading = .unavailable(AppModel.signalPackReason, unit: "°C")
    public var oilTemp: Reading = .unavailable(AppModel.signalPackReason, unit: "°C")
    public var activeDtcs: Reading = .unavailable(AppModel.signalPackReason)
    public var rxRate: Reading = .unavailable("No frames loaded", unit: "Hz")
    public var busLoad: Reading = .unavailable("No frames loaded", unit: "%")
    public var sessionBitrate: Reading = .unavailable("Bitrate is not in the session config", unit: "kbps")
    /// Last path component of the loaded fixture. Nil until a replay is loaded.
    public var loadedFixtureName: String?
    /// True when the loaded file is a shipped synthetic fixture, not a capture from this car.
    public private(set) var loadedFixtureSynthetic = false
    public var moduleMap: ModuleMap?
    /// Selected vehicle from `vehicle.get_profile`. Nil until the core answers.
    public private(set) var vehicle: VehicleRecord?
    public var inspected: InspectedReading?
    public var rightColumnMode: RightColumnMode = .inspector
    /// The Inspector and Ask Maya. Closed until a value is clicked or a question is asked.
    public var rightColumnVisible: Bool = false
    public var palettePresented: Bool = false
    /// Text the command palette opens with. Empty shows every command.
    public var paletteQuery: String = ""
    /// Replay Lab is a Developer destination. Off until Settings turns it on.
    public var developerMode: Bool = false
    /// What the owner wants to be called in the Home greeting. Stored on this Mac only.
    public var ownerName: String = UserDefaults.standard.string(forKey: AppModel.ownerNameKey) ?? "" {
        didSet { UserDefaults.standard.set(ownerName, forKey: Self.ownerNameKey) }
    }
    public static let ownerNameKey = "maya.ownerName"
    /// Diagnostics lab (ADR-015 Stage 1): simulator scenarios and the last report.
    public var diagScenarios: [DiagScenario] = []
    public var diagReport: DiagReport?
    public var diagSelectedScenario: String = "normal"
    public var diagRunning: Bool = false
    public var dryRun: DryRunReport?
    /// `observability.get_map`, as last fetched. Nil until the core answers.
    public var observabilityMap: ObservabilityMap?
    public var observabilityLoading = false
    public var observabilityError: String?
    /// Demo findings from synthetic trips. Off until the owner asks; never presented as the car's.
    public var demoFindingsEnabled = false
    public var insightReport: InsightReport?
    public var insightError: String?
    /// The sensor open on Insights.
    public var insightSensor: String?
    /// The trip Insights is looking back from. `nil` is the newest.
    public var insightTrip: Int?
    /// Findings the owner has set aside, with why. Remembered between launches, and kept apart
    /// for demo data so it can never hide a real finding.
    public private(set) var setAside: [String: SetAsideReason] =
        (UserDefaults.standard.dictionary(forKey: AppModel.setAsideStore) as? [String: String] ?? [:])
            .compactMapValues(SetAsideReason.init) {
        didSet { UserDefaults.standard.set(setAside.mapValues(\.rawValue), forKey: Self.setAsideStore) }
    }
    static let setAsideStore = "maya.setAside"
    /// The ways this car is known to fail, and what Maya makes of each.
    public var failureReport: FailureReport?
    public var failureError: String?
    /// The weak spot open on Health.
    public var weakSpot: WeakSpot?
    /// The owner's own looks at the coolant tank, oldest first. Remembered between launches.
    public private(set) var tankChecks: [TankCheck] =
        UserDefaults.standard.data(forKey: AppModel.tankStore)
            .flatMap { try? JSONDecoder().decode([TankCheck].self, from: $0) } ?? [] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(tankChecks), forKey: Self.tankStore) }
    }
    static let tankStore = "maya.tankChecks"
    /// The sensor held open on the car. `nil` shows the whole car.
    public var carSensor: String?
    /// Whether the car is drawn painted, or see-through.
    public var carPainted = false
    public var twinState: TwinState?
    public var planOutcome: PlanOutcome?
    public var planRunning = false
    public var twinError: String?
    /// Counts completed scenario runs, so a re-run of the same scenario replays its steps.
    public private(set) var diagRunCount = 0
    /// Diagnostics screen: simulated sessions, or the dry run over the held recording.
    public var diagShowsDryRun: Bool = false
    /// Real events from this run, newest first. Nothing here is synthesised.
    public private(set) var activity: [ActivityEvent] = []
    /// Bitrate from the session row that this replay created, in bit/s.
    public private(set) var sessionBitrateBps: UInt64?
    public var isStreamPaused: Bool = false
    public var liveDataFilterQuery: String = ""
    public var liveDataDirectionFilter: String = "ALL"
    public var replayRate: Double = 1.0

    public var copilotMessages: [CopilotMessage] = [
        CopilotMessage(
            sender: "maya",
            text: AppModel.observingIntroduction,
            timestamp: "Now"
        )
    ]
    public var copilotInputText: String = ""
    public var omnibarQuery: String = ""

    /// Fixture file name when a replay is loaded, otherwise "Not connected".
    public var sourceLabel: String {
        loadedFixtureName ?? "Not connected"
    }

    /// A signal Maya cannot decode in this phase. The unit is kept so the slot
    /// stays labelled; the value is never filled in.
    public func undecoded(unit: String? = nil) -> Reading {
        .unavailable(Self.signalPackReason, unit: unit)
    }

    public func sendCopilotQuery(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        copilotMessages.append(CopilotMessage(sender: "user", text: trimmed, timestamp: "Now"))
        if copilotMessages.count > 200 {
            copilotMessages.removeFirst(copilotMessages.count - 200)
        }
        copilotInputText = ""
        let reply: String
        if let assistantProvider {
            let context = assistantContext()
            let raw = assistantProvider.answer(question: trimmed, context: context)
            reply = CitationGate.review(raw, context: context).shown
        } else {
            reply = Self.honestAssistantReply
        }
        copilotMessages.append(CopilotMessage(sender: "maya", text: reply, timestamp: "Now"))
    }

    /// Findings, readings, and no library yet. Frames are not copied in (ADR-006).
    public func assistantContext() -> AssistantContext {
        let findings = visibleFindings.map {
            AssistantFinding(id: $0.id, sentence: $0.sentence, rule: $0.rule)
        }
        let slots: [(String, String, Reading)] = [
            ("reading:battery-voltage", "battery voltage", batteryVoltage),
            ("reading:coolant-temp", "coolant temperature", coolantTemp),
            ("reading:oil-temp", "oil temperature", oilTemp),
            ("reading:active-dtcs", "active fault codes", activeDtcs),
            ("reading:rx-rate", "receive rate", rxRate),
            ("reading:bus-load", "bus load", busLoad),
            ("reading:session-bitrate", "session bitrate", sessionBitrate),
        ]
        let readings = slots.map { id, name, reading in
            AssistantReading(
                id: id,
                name: name,
                text: reading.isAvailable ? reading.displayText : nil,
                unavailableReason: reading.unavailableReason
            )
        }
        return AssistantContext(findings: findings, readings: readings, library: [])
    }

    /// Set only in tests, with a fake provider. Nil until the owner's keys exist,
    /// so Ask Maya stays on the honest reply. Never a network client.
    @ObservationIgnored public var assistantProvider: (any AssistantProvider)?
    @ObservationIgnored public let core: CoreClient
    public let backup: BackupModel

    public init(core: CoreClient = CoreClient(), backup: BackupModel? = nil) {
        self.core = core
        self.backup = backup ?? BackupModel()
    }

    public var isConnected: Bool { ipcState == .connected }

    /// Frames from a loaded replay file say so; only a stored capture is "recorded".
    var framesProvenance: Provenance { loadedFixtureName != nil ? .replay : .recorded }

    /// Distinct arbitration IDs in the held frames. Counted, not decoded.
    public var idsSeen: Reading {
        guard !frames.isEmpty else { return .unavailable("No frames loaded") }
        return Reading(
            value: Double(distinctIdsCount),
            provenance: framesProvenance,
            source: ReadingSource(definition: "distinct arbitration IDs"),
            state: .unknown
        )
    }

    /// Number of distinct arbitration IDs in the held frames. Counted, not decoded.
    public private(set) var distinctIdsCount: Int = 0

    /// Frames per arbitration ID on one time axis, for the bus trace.
    public private(set) var busLanes: [BusLane] = []

    /// Maya's one-line status under the Home greeting. First person, and every
    /// claim in it is a fact the model holds (PRD §9.1). It never describes a signal.
    public var statusLine: String {
        switch ipcState {
        case .connecting:
            return "I'm starting up."
        case .disconnected, .error:
            return "My service on this Mac isn't responding, so I'm not reading anything right now."
        case .connected:
            guard let name = loadedFixtureName else {
                return "I'm not connected to a car or a recording. Load a replay and I'll listen."
            }
            let ids = distinctIdsCount
            let frameWord = frames.count == 1 ? "frame" : "frames"
            let idWord = ids == 1 ? "ID" : "IDs"
            let source = syntheticReplay
                ? "a synthetic replay of \(name), not from this car"
                : "a replay of \(name)"
            return "I'm listening to \(source): \(frames.count) \(frameWord) from \(ids) \(idWord). I can't decode signals until I have a signal pack."
        }
    }

    /// Daemon not running, or it exited. Connecting is not offline.
    public var coreOffline: Bool {
        switch ipcState {
        case .disconnected, .error: return true
        case .connecting, .connected: return false
        }
    }

    /// True once Claude and Gemini are connected. Until then Ask Maya stays reachable
    /// from its tab and the palette, but no floating composer suggests it can answer.
    public var assistantConnected = false

    /// The floating ask bar shows only when the assistant can answer and the right
    /// column is not already the Ask composer.
    public var showsFloatingAskBar: Bool {
        assistantConnected && !(rightColumnVisible && rightColumnMode == .ask)
    }

    /// Core is up, and neither a fixture nor an adapter session is loaded.
    public var showsNotConnected: Bool {
        isConnected && loadedFixtureName == nil
    }

    public var connectionPillLabel: String {
        switch ipcState {
        case .connecting: return "Connecting"
        case .disconnected, .error: return "Service offline"
        case .connected:
            if let loadedFixtureName { return "Replay of \(loadedFixtureName)" }
            return "Not connected"
        }
    }

    /// A shipped fixture is synthetic. The status must say so, and that it is not this car.
    public var syntheticReplay: Bool {
        guard let name = loadedFixtureName else { return false }
        return loadedFixtureSynthetic || ReplaySource.isSyntheticFixture(name)
    }

    /// The toolbar's source line, on every page. Neutral, not Maya's voice.
    public var sourceStatus: String {
        guard let name = loadedFixtureName else { return connectionPillLabel }
        if syntheticReplay {
            return "Synthetic replay of \(name), not from this car"
        }
        return "Replay of \(name)"
    }

    public var nicknameReading: Reading { profileText(vehicle?.nickname) }
    public var makeReading: Reading { profileText(vehicle?.make) }
    public var modelReading: Reading { profileText(vehicle?.model) }
    public var generationReading: Reading { profileText(vehicle?.generation) }
    public var modelYearReading: Reading { profileText(vehicle?.modelYear.map(String.init)) }
    public var engineReading: Reading { profileText(vehicle?.engine) }
    public var transmissionReading: Reading { profileText(vehicle?.transmission) }
    public var platformReading: Reading { profileText(vehicle?.platform) }
    public var profileKindReading: Reading { profileText(vehicle?.profileKind) }

    /// Opens the Inspector on a live key. The panel reads `inspectedReading`, which
    /// resolves the key again, so a later fixture load updates the same panel.
    public func inspect(_ key: ReadingKey, label: String) {
        inspected = InspectedReading(key: key, label: label)
        rightColumnMode = .inspector
        rightColumnVisible = true
    }

    /// Fallback for a value that has no key. The stored reading does not track updates.
    public func inspect(label: String, reading: Reading) {
        inspect(.frozen(reading), label: label)
    }

    public func reading(for key: ReadingKey) -> Reading {
        switch key {
        case .batteryVoltage: return batteryVoltage
        case .coolantTemp: return coolantTemp
        case .oilTemp: return oilTemp
        case .activeDtcs: return activeDtcs
        case .rxRate: return rxRate
        case .busLoad: return busLoad
        case .sessionBitrate: return sessionBitrate
        case .idsSeen: return idsSeen
        case .profile(let field): return profileReading(field)
        case .undecoded(let unit): return undecoded(unit: unit)
        case .frozen(let reading): return reading
        }
    }

    /// The Inspector's current value. Nil when nothing is selected.
    public var inspectedReading: Reading? {
        inspected.map { reading(for: $0.key) }
    }

    private func profileReading(_ field: ProfileField) -> Reading {
        switch field {
        case .nickname: return nicknameReading
        case .make: return makeReading
        case .model: return modelReading
        case .generation: return generationReading
        case .modelYear: return modelYearReading
        case .engine: return engineReading
        case .transmission: return transmissionReading
        case .platform: return platformReading
        case .profileKind: return profileKindReading
        }
    }

    /// Opens Ask Maya. A non-empty query is sent through the honest reply path.
    public func showAsk(query: String? = nil) {
        if let query {
            sendCopilotQuery(query)
        }
        rightColumnMode = .ask
        rightColumnVisible = true
        palettePresented = false
    }

    public func applyVehicle(_ record: VehicleRecord?) {
        vehicle = record
    }

    private func profileText(_ value: String?) -> Reading {
        guard vehicle != nil else { return .unavailable(connectionPillLabel) }
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else { return .unavailable(Self.profileMissing) }
        return Reading(
            text: trimmed,
            provenance: .reference,
            source: ReadingSource(definition: "vehicle.get_profile"),
            state: .inactive
        )
    }

    /// Lists Stage 1 scenarios. Does not start a simulated session.
    public func refreshDiagScenarios() async {
        let core = self.core
        do {
            let list = try await Task.detached { try core.diagScenarios() }.value
            diagScenarios = list.scenarios
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Runs one simulated diagnostic session in the core. It cannot reach the car.
    public func runDiagnostics(_ scenario: String? = nil) async {
        let key = scenario ?? diagSelectedScenario
        diagSelectedScenario = key
        diagRunning = true
        defer { diagRunning = false }
        let core = self.core
        do {
            let (list, report) = try await Task.detached {
                (try core.diagScenarios(), try core.diagSimulate(key))
            }.value
            diagScenarios = list.scenarios
            diagReport = report
            diagRunCount += 1
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Fetches the observability map. A map that fails the honesty check is dropped, not shown.
    public func refreshObservability() async {
        let core = self.core
        observabilityLoading = true
        defer { observabilityLoading = false }
        do {
            let map = try await Task.detached { try core.observabilityMap() }.value
            if let problem = map.honestyViolations.first {
                observabilityMap = nil
                observabilityError = "The map was withheld because it claimed a reading it did not make: \(problem)"
            } else {
                observabilityMap = map
                observabilityError = nil
            }
        } catch {
            observabilityMap = nil
            observabilityError = error.localizedDescription
        }
    }

    /// Switch the synthetic demo findings on or off. Off clears them.
    public func setDemoFindings(_ on: Bool) async {
        demoFindingsEnabled = on
        guard on else {
            insightTrip = nil
            insightReport = nil
            insightError = nil
            await refreshFailures()
            return
        }
        let core = self.core
        do {
            insightReport = try await Task.detached { try core.insightDemo() }.value
            insightError = nil
        } catch {
            insightReport = nil
            insightError = error.localizedDescription
        }
        await refreshFailures()
    }

    public func refreshFailures() async {
        let (core, demo, tank) = (self.core, demoFindingsEnabled, tankChecks)
        do {
            let report = try await Task.detached { try core.failures(demo: demo, tank: tank) }.value
            // Demo data may have been switched, or a look saved, while this was on its way.
            guard demo == demoFindingsEnabled, tank == tankChecks else { return }
            failureReport = report
            failureError = nil
        } catch {
            failureReport = nil
            failureError = error.localizedDescription
        }
    }

    public func saveTankCheck(level: Double, toppedUp: Bool, date: Date = .now) async {
        tankChecks.append(TankCheck(date: date, level: level, toppedUp: toppedUp))
        await refreshFailures()
    }

    public func removeLastTankCheck() async {
        _ = tankChecks.popLast()
        await refreshFailures()
    }

    /// Weak spots with a first sign, or a coolant reading worth a second look.
    public var weakSpotsShowing: [WeakSpotStory] {
        guard let failureReport, failureReport.synthetic == demoFindingsEnabled else { return [] }
        return WeakSpot.allCases
            .filter { (failureReport.state($0) ?? .steady) >= .watch }
            .map { WeakSpotStory(spot: $0, report: failureReport) }
    }

    public func openWeakSpot(_ spot: WeakSpot) {
        weakSpot = spot
        carSensor = nil
        selection = .health
    }

    /// The weak spot whose first sign this sensor is showing, if any.
    public func weakSpot(on sensor: CarSensor) -> WeakSpot? {
        guard let failureReport, failureReport.synthetic == demoFindingsEnabled else { return nil }
        return WeakSpot.allCases.first {
            $0.sensorCode == sensor.code && (failureReport.state($0) ?? .steady) >= .watch
        }
    }

    public func refreshTwin() async {
        let core = self.core
        do {
            twinState = try await Task.detached { try core.twinState() }.value
            twinError = nil
        } catch {
            twinError = error.localizedDescription
        }
    }

    /// Ask for a change in plain words. The core matches it against its closed catalogue and
    /// rehearses it on the twin. Nothing reaches the car.
    public func rehearse(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        planRunning = true
        defer { planRunning = false }
        let core = self.core
        do {
            planOutcome = try await Task.detached { try core.rehearse(trimmed) }.value
            twinError = nil
        } catch {
            planOutcome = nil
            twinError = error.localizedDescription
        }
        await refreshTwin()
    }

    public func rollbackTwin() async {
        let core = self.core
        do {
            try await Task.detached { try core.twinRollback() }.value
            planOutcome = nil
            twinError = nil
        } catch {
            twinError = error.localizedDescription
        }
        await refreshTwin()
    }

    /// Findings the owner has not set aside. A finding on several sensors stays until all are.
    public var openFindings: [InsightFinding] {
        let aside = Set(sensors.filter { setAsideReason($0) != nil }.map(\.id))
        return visibleFindings.filter { finding in finding.anomalies.contains { !aside.contains($0.signal) } }
    }

    /// Every watched sensor in the visible report, the ones that need attention first.
    public var sensors: [Sensor] {
        guard demoFindingsEnabled, let insightReport, insightReport.synthetic else { return [] }
        return Sensor.all(insightReport.traces)
    }

    public func setAsideReason(_ sensor: Sensor) -> SetAsideReason? {
        setAside[Self.setAsideKey(sensor)]
    }

    public func setAside(_ sensor: Sensor, _ reason: SetAsideReason?) {
        setAside[Self.setAsideKey(sensor)] = reason
    }

    /// The verdict is part of the key, so a watch that is later confirmed comes back.
    private static func setAsideKey(_ sensor: Sensor) -> String {
        // Only synthetic trips exist today. Real ones must use another prefix.
        "demo:\(sensor.id):\(sensor.latest.rawValue)"
    }

    /// What Maya makes of a sensor on the car: the series that come from it, worst first.
    public func watched(_ sensor: CarSensor) -> [Sensor] {
        sensors.filter { sensor.signals.contains($0.id) }
    }

    /// The worst verdict on a car sensor, leaving out what the owner set aside.
    public func verdict(_ sensor: CarSensor) -> SensorVerdict? {
        let watched = watched(sensor)
        let drifting = watched.filter { setAsideReason($0) == nil }.map(\.latest).max()
        let failing = weakSpot(on: sensor).flatMap { failureReport?.state($0) }
        return [drifting, failing].compactMap(\.self).max() ?? (watched.isEmpty ? nil : .steady)
    }

    /// Opens Health with one sensor picked out on the car.
    public func showOnCar(_ code: String) {
        carSensor = code
        selection = .health
    }

    public func openInsight(_ signal: String?) {
        insightSensor = signal ?? insightSensor
        insightTrip = nil
        selection = .insights
    }

    public var visibleFindings: [InsightFinding] {
        FindingsPresentation.visible(report: insightReport, demoEnabled: demoFindingsEnabled)
    }

    /// Stage 2 analysis over the frames the core holds now. Sends nothing.
    public func runDryRun() async {
        let core = self.core
        do {
            dryRun = try await Task.detached { try core.diagDryRun() }.value
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Appends a real event. The list is capped so a long run stays light.
    public func record(_ kind: ActivityEvent.Kind, detail: String?, at date: Date = Date()) {
        activity.insert(ActivityEvent(kind: kind, detail: detail, date: date), at: 0)
        if activity.count > 50 { activity.removeLast(activity.count - 50) }
    }

    /// Find the daemon and connect with persistent storage. Used on app launch.
    public func connectAutomatically() async {
        ipcState = .connecting
        let root = CoreLocator.repoRoot()
        guard let binary = CoreLocator.daemonBinary(repoRoot: root) else {
            ipcState = .error("maya-daemon not found; run `cargo build -p maya-daemon` in core/ or set MAYA_DAEMON")
            return
        }
        await connect(binary: binary, repoRoot: root, storage: .persistent)
    }

    public func connect(
        binary: URL,
        repoRoot: URL,
        storage: CoreStorage,
        extraEnvironment: [String: String] = [:]
    ) async {
        ipcState = .connecting
        let core = self.core
        var env = extraEnvironment
        env["MAYA_ROOT"] = repoRoot.path
        do {
            let hello = try await Task.detached {
                try core.startDaemon(binary: binary, extraEnvironment: env, storage: storage)
                return try core.hello()
            }.value
            ipcState = core.state
            coreVersion = hello.coreVersion
            writeCapable = hello.writeCapable
            connectedSubtitle = "Service online"
            record(.coreConnected, detail: "Version \(hello.coreVersion)")
            await refresh()
            await refreshObservability()
        } catch {
            core.stop()
            ipcState = .error(error.localizedDescription)
            record(.coreUnreachable, detail: error.localizedDescription)
        }
    }

    public func disconnect() {
        core.shutdown()
        ipcState = .disconnected
        record(.coreDisconnected, detail: nil)
        moduleMap = nil
        observabilityMap = nil
        observabilityError = nil
        applyVehicle(nil)
        frames = []
        frameCount = 0
        loadedFixtureName = nil
        loadedFixtureSynthetic = false
        sessionBitrateBps = nil
        connection = .adapterDisconnected
        recomputeTrafficReadings()
    }

    /// Reload fixtures and sessions from the core.
    public func refresh() async {
        let core = self.core
        do {
            let (fixtures, sessions, moduleMap, vehicle) = try await Task.detached {
                (
                    try core.listFixtures(),
                    try core.sessions(),
                    try core.moduleMap(),
                    try core.vehicleProfile()
                )
            }.value
            self.fixtures = fixtures
            self.sessions = sessions
            self.moduleMap = moduleMap
            applyVehicle(vehicle)
            lastError = nil
            let backup = self.backup
            Task { await backup.update(sessions) }
        } catch {
            lastError = error.localizedDescription
            ipcState = core.state
        }
    }

    /// Replay a fixture through the core's `CanSource` path and show its frames.
    public func loadFixture(_ path: String) async {
        let core = self.core
        let limit = frameLimit
        busy = true
        defer { busy = false }
        do {
            let (status, views, bitrate) = try await Task.detached {
                let status = try core.replayLoad(path: path)
                let views = try core.frames(limit: limit)
                let sessions = try core.sessions()
                let bitrate = sessions.first { $0.id == status.sessionId }?.bitrate
                return (status, views, bitrate)
            }.value
            applyReplay(
                status: status,
                views: views,
                name: URL(fileURLWithPath: path).lastPathComponent,
                bitrateBps: bitrate.flatMap { $0 > 0 ? UInt64($0) : nil },
                sourcePath: path
            )
            await refresh()
            await refreshObservability()
        } catch {
            lastError = error.localizedDescription
            ipcState = core.state
        }
    }

    public func applyReplay(status: CaptureStatus, views: [FrameView], name: String, bitrateBps: UInt64? = nil, sourcePath: String? = nil) {
        frameCount = status.frameCount
        frames = views.enumerated().map { index, frame in
            FrameRow(
                id: index,
                timestampNs: frame.timestampNs,
                arbitrationId: frame.arbitrationId,
                dlc: frame.dlc,
                dataHex: frame.dataHex,
                direction: frame.direction
            )
        }
        connection = .replay
        connectedSubtitle = "Replay"
        lastSessionSummary = "Replay \(name): \(status.frameCount) RX frames • listen-only"
        loadedFixtureName = name
        loadedFixtureSynthetic = ReplaySource.isSyntheticFixture(sourcePath ?? name) || ReplaySource.isSyntheticFixture(name)
        sessionBitrateBps = bitrateBps
        let frameWord = status.frameCount == 1 ? "frame" : "frames"
        // One event per replay. The core also logs it as a session, but nothing was
        // recorded from the car, so "Session recorded" would overstate it.
        record(.replayLoaded, detail: "\(name), \(status.frameCount) \(frameWord)")
        // Voltages, temperatures and DTC counts are not decoded from raw frames.
        batteryVoltage = .unavailable(Self.signalPackReason, unit: "V")
        coolantTemp = .unavailable(Self.signalPackReason, unit: "°C")
        oilTemp = .unavailable(Self.signalPackReason, unit: "°C")
        activeDtcs = .unavailable(Self.signalPackReason)
        recomputeTrafficReadings()

        // The core is authoritative and in this version always reports false.
        transmitting = status.transmitting
        writeCapable = false
        lastError = nil
    }

    /// RX rate and bus load from the frames currently held, plus the session bitrate.
    private func recomputeTrafficReadings() {
        let stamps = frames.map(\.timestampNs)
        if let hz = BusMetrics.rxRateHz(timestampNs: stamps) {
            rxRate = Reading(
                value: hz,
                unit: "Hz",
                provenance: framesProvenance,
                source: ReadingSource(definition: "intervals/span"),
                state: .unknown
            )
        } else if frames.isEmpty {
            rxRate = .unavailable("No frames loaded", unit: "Hz")
        } else {
            rxRate = .unavailable("Not enough timestamp span to compute RX rate", unit: "Hz")
        }

        sessionBitrate = bitrateReading(bps: sessionBitrateBps)

        if frames.isEmpty {
            busLoad = .unavailable("No frames loaded", unit: "%")
            return
        }
        guard let bitrate = sessionBitrateBps, bitrate > 0 else {
            busLoad = .unavailable("Bitrate is not in the session config", unit: "%")
            return
        }
        guard BusMetrics.timestampSpanSeconds(stamps) != nil else {
            busLoad = .unavailable("Not enough timestamp span to compute bus load", unit: "%")
            return
        }
        guard let samples = trafficSamples(from: frames) else {
            busLoad = .unavailable("Arbitration id is not a hex CAN id", unit: "%")
            return
        }
        guard let fraction = BusMetrics.busLoad(samples: samples, bitrateBps: bitrate) else {
            busLoad = .unavailable("Frame length is not classical CAN", unit: "%")
            return
        }
        busLoad = Reading(
            value: fraction * 100,
            unit: "%",
            provenance: framesProvenance,
            source: ReadingSource(definition: "frame-bits/span/bitrate"),
            state: .unknown
        )
    }

    private func bitrateReading(bps: UInt64?) -> Reading {
        guard let bps, bps > 0 else {
            return .unavailable("Bitrate is not in the session config", unit: "kbps")
        }
        return Reading(
            value: Double(bps) / 1000,
            unit: "kbps",
            provenance: framesProvenance,
            source: ReadingSource(definition: "declared by the recording"),
            state: .unknown
        )
    }

    private func trafficSamples(from frames: [FrameRow]) -> [CanTrafficSample]? {
        var samples: [CanTrafficSample] = []
        for frame in frames {
            guard let extended = BusMetrics.isExtendedIdentifier(frame.arbitrationId) else {
                return nil
            }
            samples.append(CanTrafficSample(timestampNs: frame.timestampNs, dlc: frame.dlc, extended: extended))
        }
        return samples
    }
}

/// Formats a hex string into spaced 2-byte (4-character) chunks (e.g. "0100 0000 0000 0000").
public func formatHexPayload(_ hex: String) -> String {
    let clean = hex.filter { $0.isHexDigit }
    guard !clean.isEmpty else { return hex }
    var chunks: [String] = []
    var index = clean.startIndex
    while index < clean.endIndex {
        let nextIndex = clean.index(index, offsetBy: 4, limitedBy: clean.endIndex) ?? clean.endIndex
        chunks.append(String(clean[index..<nextIndex]).uppercased())
        index = nextIndex
    }
    return chunks.joined(separator: " ")
}

/// Request and response bytes, one pair at a time: "22 F1 87".
public func spacedBytes(_ hex: String) -> String {
    stride(from: 0, to: hex.count, by: 2).map { offset in
        let start = hex.index(hex.startIndex, offsetBy: offset)
        return String(hex[start..<hex.index(start, offsetBy: min(2, hex.count - offset))])
    }
    .joined(separator: " ")
}
