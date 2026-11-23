import Foundation
@testable import MayaKit
import Testing

private let repoRoot = CoreLocator.repoRoot()
private let daemon = CoreLocator.daemonBinary(environment: [:], repoRoot: repoRoot)

private func signal(
    id: String = "pack:SIG",
    state: ObservabilityState,
    value: Double? = nil,
    evidence: ObservabilityEvidence? = nil,
    lastSeenNs: UInt64? = nil,
    sampleCount: UInt64 = 0
) -> ObservabilitySignal {
    ObservabilitySignal(
        id: id, key: "sig", name: "Signal", state: state, stateLabel: state.label, reason: "r",
        definedBy: nil, source: nil, retrieval: nil, sensorType: nil, unit: "V",
        updateRateHz: nil, lastSeenNs: lastSeenNs, sampleCount: sampleCount, value: value, evidence: evidence
    )
}

private let evidence = ObservabilityEvidence(frameIndex: 3, timestampNs: 10, canId: "0x086", dataHex: "01")

@Test func recordingDirectionNamesTheFileNotATransmit() {
    #expect(RecordingDirection.options == ["ALL", "RX", "TX"])
    #expect(RecordingDirection.label("ALL") == "All")
    #expect(RecordingDirection.label("RX") == "Recorded RX")
    #expect(RecordingDirection.label("TX") == "Recorded TX")
    #expect(RecordingDirection.help.contains("recording"))
    #expect(!RecordingDirection.label("TX").localizedCaseInsensitiveContains("sent"))
}

@Test func verifiedAndUnverifiedDoNotShareWatch() {
    #expect(VerificationTone.mark("verified") == .ok)
    #expect(VerificationTone.mark("unverified") == .info)
    #expect(VerificationTone.mark("verified") != VerificationTone.mark("unverified"))
    #expect(VerificationTone.mark("verified") != .watch)
    #expect(VerificationTone.mark("unverified") != .watch)
}

@Test func openingDiagnosticsDoesNotStartASession() {
    #expect(DiagnosticsPresentation.startsSessionOnAppear == false)
}

@Test func planeChromeNamesTheStageAndTheNotReceivedCountOnlyWhenTheMapWasRead() {
    let unread = PlaneChrome(map: nil)
    #expect(unread.stage == "Stage not read")
    #expect(unread.framesSent == "Not received: not read")
    #expect(!unread.framesSent.localizedCaseInsensitiveContains("sent"))
    #expect(!unread.framesSentHelp.localizedCaseInsensitiveContains("sent"))
    #expect(PlaneChrome.notReceivedTone == "info")
    #expect(PlaneChrome.notReceivedTone != "ok")

    let map = ObservabilityMap(
        stage: ObservabilityStage(number: 1, key: "simulated", name: "Simulated", summary: "Nothing reaches the car."),
        framesSent: 0,
        capture: ObservabilityCapture(sourceKind: nil, frameCount: 0, firstNs: nil, lastNs: nil),
        signals: [],
        packIssues: []
    )
    let read = PlaneChrome(map: map)
    #expect(read.stage == "Stage 1, Simulated")
    #expect(read.framesSent == "Not received: 0")
    #expect(read.framesSentHelp.contains("did not receive"))
    #expect(!read.framesSent.localizedCaseInsensitiveContains("sent"))
    #expect(read.stageHelp == "Nothing reaches the car.")
}

@Test func stateLabelsAreTheFourRequiredPhrasesPlusOneHonestGap() {
    #expect(ObservabilityState.decodedLive.label == "decoded live")
    #expect(ObservabilityState.decodedFromRecording.label == "decoded from recording")
    #expect(ObservabilityState.needsReadRequest.label == "needs a read request (Stage 3)")
    #expect(ObservabilityState.notInPack.label == "not in pack")
    #expect(ObservabilityState.definedNotSeen.label == "defined, not seen in this capture")
}

@Test func aValueNeverReachesTheScreenUnlessTheCoreReadIt() {
    // The honesty test: every non-decoded state, handed a value anyway, still shows a dash.
    for state in ObservabilityState.allCases where !state.isDecoded {
        let s = signal(state: state, value: 12.6, evidence: evidence, lastSeenNs: 10, sampleCount: 4)
        #expect(!s.reading.isAvailable, "\(state) must not display a value it did not read")
        #expect(s.reading.displayValue == Reading.placeholder)
        #expect(!s.honestyViolations.isEmpty, "\(state) carrying a value must be flagged")
    }
    // A decoded state without evidence is also refused.
    let bare = signal(state: .decodedFromRecording, value: 12.6)
    #expect(!bare.reading.isAvailable)
    #expect(!bare.honestyViolations.isEmpty)
    // A decoded state with a value and its evidence frame is shown, with the right provenance.
    let live = signal(state: .decodedLive, value: 12.6, evidence: evidence, lastSeenNs: 10, sampleCount: 2)
    #expect(live.honestyViolations.isEmpty)
    #expect(live.reading.provenance == .live)
    #expect(live.reading.value == 12.6)
    let recorded = signal(state: .decodedFromRecording, value: 12.6, evidence: evidence, lastSeenNs: 10, sampleCount: 2)
    #expect(recorded.reading.provenance == .replay)
}

@Test func aNonDecodedSignalWithNothingReadIsClean() {
    for state in ObservabilityState.allCases where !state.isDecoded {
        let s = signal(state: state)
        #expect(s.honestyViolations.isEmpty)
        #expect(!s.reading.isAvailable)
    }
}

@Test func mapDecodesFromTheWireFormat() throws {
    let json = """
    {"stage":{"number":1,"key":"simulated","name":"Simulated","summary":"s"},
     "frames_sent":0,"pack_issues":[],
     "capture":{"source_kind":"replay","frame_count":2,"first_ns":5,"last_ns":9},
     "signals":[{"id":"generic-obd:PID_05","key":"coolant_temperature","name":"Coolant temperature",
       "state":"needs_read_request","state_label":"needs a read request (Stage 3)","reason":"r",
       "defined_by":{"pack_id":"generic-obd","pack_version":"1.0.0","identifier":"PID_05","verification":"unverified"},
       "source":{"kind":"obd_pid","id":"0x05"},"retrieval":"request","sensor_type":null,"unit":null,
       "update_rate_hz":null,"last_seen_ns":null,"sample_count":0,"value":null,"evidence":null}]}
    """
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    let map = try decoder.decode(ObservabilityMap.self, from: Data(json.utf8))
    #expect(map.stage.number == 1)
    #expect(map.framesSent == 0)
    #expect(map.signals[0].state == .needsReadRequest)
    #expect(map.signals[0].source?.id == "0x05")
    #expect(map.signals[0].definedBy?.identifier == "PID_05")
    #expect(map.honestyViolations.isEmpty)
}

@Test func aMapWithAForgedSentCounterOrABadSignalIsFlagged() {
    var map = ObservabilityMap(
        stage: ObservabilityStage(number: 1, key: "simulated", name: "Simulated", summary: "s"),
        framesSent: 0,
        capture: ObservabilityCapture(sourceKind: nil, frameCount: 0, firstNs: nil, lastNs: nil),
        signals: [signal(state: .notInPack, value: 1)],
        packIssues: []
    )
    #expect(!map.honestyViolations.isEmpty)
    map.signals = []
    #expect(map.honestyViolations.isEmpty)
}

@Suite(.enabled(if: daemon != nil, "build maya-daemon first: cd core && cargo build -p maya-daemon"))
struct ObservabilityCoreTests {
    private func started() throws -> (CoreClient, URL) {
        let dataDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("maya-swift-obs-\(UUID().uuidString)")
        let client = CoreClient()
        try client.startDaemon(
            binary: try #require(daemon),
            extraEnvironment: ["MAYA_ROOT": repoRoot.path, "MAYA_DATA_DIR": dataDir.path],
            storage: .memory
        )
        return (client, dataDir)
    }

    @Test func bundledFixtureListsEveryPackSignalAndShowsNoValue() throws {
        let (client, dir) = try started()
        defer { client.shutdown(); try? FileManager.default.removeItem(at: dir) }
        let fixtures = try client.listFixtures()
        let traffic = try #require(fixtures.first { $0.hasSuffix("mqb-traffic.jsonl") })
        _ = try client.replayLoad(path: traffic)
        let map = try client.observabilityMap()
        #expect(map.stage.key == "simulated")
        #expect(map.framesSent == 0)
        #expect(map.capture.sourceKind == "replay")
        let packIds = ["generic-obd:PID_05", "generic-obd:PID_0C", "generic-obd:PID_0D"]
        for id in packIds {
            let s = try #require(map.signals.first { $0.id == id })
            #expect(s.state == .needsReadRequest)
            #expect(s.definedBy?.packId == "generic-obd")
            #expect(s.source?.kind == "obd_pid")
            #expect(!s.reading.isAvailable)
        }
        let battery = try #require(map.signals.first { $0.id == "wanted:battery_voltage" })
        #expect(battery.state == .notInPack)
        #expect(map.signals.allSatisfy { $0.value == nil && !$0.state.isDecoded })
        #expect(map.honestyViolations.isEmpty)
        #expect(map.packIssues.isEmpty)
    }

    @Test func modelHoldsTheMapAndRefreshesItAfterAReplay() async throws {
        let (client, dir) = try started()
        defer { client.shutdown(); try? FileManager.default.removeItem(at: dir) }
        let model = await AppModel(core: client)
        await model.refreshObservability()
        let before = await model.observabilityMap
        #expect(before?.capture.frameCount == 0)
        let fixtures = try client.listFixtures()
        let traffic = try #require(fixtures.first { $0.hasSuffix("mqb-traffic.jsonl") })
        await model.loadFixture(traffic)
        let after = await model.observabilityMap
        #expect((after?.capture.frameCount ?? 0) > 400)
    }
}

@Test func everyStateHasItsOwnGlyphLabelAndExplanation() {
    let states = ObservabilityState.allCases
    #expect(Set(states.map(\.glyph)).count == states.count, "no two states share a glyph")
    #expect(Set(states.map(\.label)).count == states.count)
    #expect(states.allSatisfy { !$0.explanation.isEmpty })
}

@Test func countsPerStateAddUpToTheSignalList() {
    let map = ObservabilityMap(
        stage: ObservabilityStage(number: 1, key: "simulated", name: "Simulated", summary: "s"),
        framesSent: 0,
        capture: ObservabilityCapture(sourceKind: nil, frameCount: 0, firstNs: nil, lastNs: nil),
        signals: [
            signal(id: "a", state: .needsReadRequest), signal(id: "b", state: .needsReadRequest),
            signal(id: "c", state: .notInPack),
        ],
        packIssues: []
    )
    #expect(map.count(of: .needsReadRequest) == 2)
    #expect(map.count(of: .notInPack) == 1)
    #expect(ObservabilityState.allCases.reduce(0) { $0 + map.count(of: $1) } == map.signals.count)
}
