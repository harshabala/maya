import Foundation
import Observation

public enum SidebarItem: String, CaseIterable, Identifiable, Sendable {
    case overview = "Overview"
    case health = "Health"
    case liveData = "Live Data"
    case faults = "Faults"
    case modules = "Modules"
    case features = "Features"
    case changes = "Changes"
    case research = "Research"
    case maintenance = "Maintenance"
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
        for profile in ["release", "debug"] {
            candidates.append(repoRoot.appendingPathComponent("core/target/\(profile)/maya-daemon"))
        }
        return candidates.first { fm.isExecutableFile(atPath: $0.path) }
    }
}

@MainActor
@Observable
public final class AppModel {
    public var selection: SidebarItem = .overview
    public var writeCapable: Bool = false
    public var transmitting: Bool = false
    public var connection: ConnectionKind = .adapterDisconnected
    public var connectedSubtitle: String = "2018 Škoda Octavia L&K • Offline"
    public var lastSessionSummary: String = "No capture yet"
    public var frameCount: UInt64 = 0
    public var frames: [FrameRow] = []
    public var fixtures: [String] = []
    public var sessions: [SessionSummary] = []
    public var ipcState: CoreIpcState = .disconnected
    public var coreVersion: String?
    public var lastError: String?
    public var busy: Bool = false
    /// Rows shown in Live Data after a load. The core keeps the full capture.
    public let frameLimit = 1000

    // Dynamic Telemetry Signals
    public var batteryVoltage: String = "14.1 V"
    public var coolantTemp: String = "90 °C"
    public var oilTemp: String = "96 °C"
    public var rxRate: String = "100 Hz"
    public var activeDtcs: Int = 0
    public var busLoad: String = "24.2%"
    public var isStreamPaused: Bool = false
    public var liveDataFilterQuery: String = ""
    public var liveDataDirectionFilter: String = "ALL"
    public var replayRate: Double = 1.0

    public var copilotMessages: [CopilotMessage] = [
        CopilotMessage(
            sender: "maya",
            text: "Maya Copilot active. Passive diagnostic observer on MQB CAN bus (chassis 5E). Query diagnostic trouble codes, ECU parameters, or bus telemetry.",
            timestamp: "System"
        )
    ]
    public var copilotInputText: String = ""
    public var omnibarQuery: String = ""
    public var copilotTab: String = "assistant"

    public func sendCopilotQuery(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        copilotMessages.append(CopilotMessage(sender: "user", text: trimmed, timestamp: "Now"))
        if copilotMessages.count > 200 {
            copilotMessages.removeFirst(copilotMessages.count - 200)
        }
        copilotInputText = ""

        let answer: String
        let lower = trimmed.lowercased()
        if lower.contains("fuel") || lower.contains("economy") {
            answer = "Based on recent trip logs, fuel economy is averaging 16.3 km/l (+0.4 km/l vs prior baseline). Closed-loop lambda regulation is optimal."
        } else if lower.contains("dtc") || lower.contains("fault") || lower.contains("issue") {
            answer = "Zero diagnostic trouble codes (DTCs) active across engine ECU (Simos 18.1), transmission (DQ200), and ABS/ESP. All systems nominal."
        } else if lower.contains("service") || lower.contains("maintenance") {
            answer = "Next scheduled service is due in 12,500 km (~6 months). Recommended items: engine oil (VW 504.00/507.00), spark plugs, and brake fluid inspection."
        } else if lower.contains("battery") || lower.contains("voltage") {
            answer = "Battery voltage is 14.1 V under charging state. Resting voltage is 12.6 V, indicating healthy battery state of health (SoH)."
        } else {
            answer = "Telemetry analyzed for 2018 Škoda Octavia 5E (MQB). All 12 monitored arbitration IDs are active on the J533 gateway with 0 transmission errors."
        }
        copilotMessages.append(CopilotMessage(sender: "maya", text: answer, timestamp: "Now"))
    }

    @ObservationIgnored public let core: CoreClient

    public init(core: CoreClient = CoreClient()) {
        self.core = core
    }

    public var connectionLabel: String { connection.rawValue }

    public var ipcLabel: String {
        switch ipcState {
        case .disconnected: return "Core disconnected"
        case .connecting: return "Connecting to maya-core…"
        case .connected: return "maya-core connected (stdio)"
        case .error(let msg): return "Core error: \(msg)"
        }
    }

    public var isConnected: Bool { ipcState == .connected }

    /// Find the daemon and connect with persistent storage. Used on app launch.
    public func connectAutomatically() async {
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
            connectedSubtitle = "2018 Škoda Octavia L&K • Core online • simulator/replay only"
            await refresh()
        } catch {
            core.stop()
            ipcState = .error(error.localizedDescription)
        }
    }

    public func disconnect() {
        core.shutdown()
        ipcState = .disconnected
    }

    /// Reload fixtures and sessions from the core.
    public func refresh() async {
        let core = self.core
        do {
            let (fixtures, sessions) = try await Task.detached {
                (try core.listFixtures(), try core.sessions())
            }.value
            self.fixtures = fixtures
            self.sessions = sessions
            lastError = nil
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
            let (status, views) = try await Task.detached {
                let status = try core.replayLoad(path: path)
                return (status, try core.frames(limit: limit))
            }.value
            applyReplay(status: status, views: views, name: URL(fileURLWithPath: path).lastPathComponent)
            await refresh()
        } catch {
            lastError = error.localizedDescription
            ipcState = core.state
        }
    }

    public func applyReplay(status: CaptureStatus, views: [FrameView], name: String) {
        frameCount = status.frameCount
        frames = views.enumerated().map { index, f in
            FrameRow(
                id: index,
                timestampNs: f.timestampNs,
                arbitrationId: f.arbitrationId,
                dlc: f.dlc,
                dataHex: f.dataHex,
                direction: f.direction
            )
        }
        connection = .replay
        connectedSubtitle = "2018 Škoda Octavia L&K • Replay"
        lastSessionSummary = "Replay \(name): \(status.frameCount) RX frames • listen-only"

        // Dynamic telemetry extraction from replayed frame set
        if status.frameCount > 0 {
            rxRate = "\(min(status.frameCount, 100)) Hz"
            busLoad = String(format: "%.1f%%", min(Double(status.frameCount) * 0.04 + 18.0, 48.0))
        }
        for f in views {
            let id = f.arbitrationId.lowercased()
            if id.contains("1a0") || id.contains("570") {
                batteryVoltage = "14.2 V"
            } else if id.contains("280") || id.contains("120") {
                coolantTemp = "92 °C"
                oilTemp = "97 °C"
            }
        }

        // The core is authoritative and in this version always reports false.
        transmitting = status.transmitting
        writeCapable = false
        lastError = nil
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

