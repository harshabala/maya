import Foundation
@testable import MayaKit
import Testing

private func row(_ id: Int, _ ms: Double, _ arb: String, _ hex: String) -> FrameRow {
    FrameRow(id: id, timestampNs: UInt64(ms * 1_000_000), arbitrationId: arb, dlc: 8, dataHex: hex, direction: "rx")
}

/// Reads a simulated fixture from the repo exactly as written, skipping the header line.
private func fixtureFrames(_ name: String) throws -> [FrameRow] {
    let repo = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let url = repo.appendingPathComponent("fixtures/simulated/\(name)")
    let lines = try String(contentsOf: url, encoding: .utf8).split(separator: "\n")
    return try lines.enumerated().compactMap { index, line in
        let object = try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any]
        guard let ts = object?["timestamp_ns"] as? NSNumber,
              let arb = object?["arbitration_id"] as? NSNumber,
              let hex = object?["data_hex"] as? String else { return nil }
        return FrameRow(
            id: index,
            timestampNs: ts.uint64Value,
            arbitrationId: String(format: "0x%03X", arb.intValue),
            dlc: 8,
            dataHex: hex,
            direction: "rx"
        )
    }
}

@Test func hexParsingAcceptsSpacesAndDropsOddNibbles() {
    #expect(CanIdAggregator.bytes(fromHex: "AA01ff") == [0xAA, 0x01, 0xFF])
    #expect(CanIdAggregator.bytes(fromHex: "AA 01 FF") == [0xAA, 0x01, 0xFF])
    #expect(CanIdAggregator.bytes(fromHex: "AA0") == [0xAA])
    #expect(CanIdAggregator.bytes(fromHex: "") == [])
}

@Test func repeatingIdHasRatePeriodAndChangedBytes() {
    let frames = [
        row(0, 0, "0x280", "0000000000000000"),
        row(1, 10, "0x280", "0001000000000000"),
        row(2, 20, "0x280", "0002000000000000"),
        row(3, 5, "0x100", "1100"),
    ]
    let stats = CanIdAggregator.stats(frames)
    #expect(stats.map(\.id) == ["0x100", "0x280"])
    let engine = try! #require(stats.last)
    #expect(engine.count == 3)
    #expect(abs((engine.rateHz ?? 0) - 100) < 1e-9)
    #expect(abs((engine.periodMs ?? 0) - 10) < 1e-9)
    #expect(engine.lastPayload == [0, 2, 0, 0, 0, 0, 0, 0])
    #expect(engine.changedInLast == [1])
    #expect(engine.changeCounts == [0, 2, 0, 0, 0, 0, 0, 0])
    let single = try! #require(stats.first)
    #expect(single.rateHz == nil)
    #expect(single.periodMs == nil)
    #expect(single.changedInLast.isEmpty)
}

@Test func captureOrderDoesNotChangeTheResult() {
    let ordered = [row(0, 0, "0x1", "00"), row(1, 4, "0x1", "01"), row(2, 8, "0x1", "02")]
    #expect(CanIdAggregator.stats(ordered) == CanIdAggregator.stats(ordered.reversed()))
}

@Test func mqbIdleFixtureHasOneFramePerId() throws {
    let stats = CanIdAggregator.stats(try fixtureFrames("mqb-idle.jsonl"))
    #expect(stats.count == 12)
    #expect(stats.allSatisfy { $0.count == 1 && $0.rateHz == nil && $0.periodMs == nil && $0.jitterMs == nil })
    #expect(stats.allSatisfy { $0.lastPayload.count == 8 })
}

@Test func genericObdFixtureHasOneFramePerId() throws {
    let frames = try fixtureFrames("generic-obd-idle.jsonl")
    let stats = CanIdAggregator.stats(frames)
    #expect(stats.count == frames.count)
    #expect(stats.first(where: { $0.id == "0x110" })?.lastPayload.first == 0xAA)
}

@Test func greetingAddsTheOwnersName() {
    #expect(Greeting.text(hour: 20, name: "Harsha") == "Good evening, Harsha")
    #expect(Greeting.text(hour: 20, name: "  ") == "Good evening")
}

@Test @MainActor func activityRecordsRealEventsNewestFirst() {
    let model = AppModel()
    let status = CaptureStatus(
        active: false, mode: "replay", sourceKind: "replay", sessionId: "abcdef1234",
        frameCount: 2, transmitting: false, listenOnly: true, logSha256: nil
    )
    model.applyReplay(status: status, views: [], name: "mqb-idle.jsonl")
    #expect(model.activity.map(\.kind) == [.sessionRecorded, .replayLoaded])
    #expect(model.activity.last?.detail == "mqb-idle.jsonl · 2 frames")
    #expect(model.activity.first?.detail == "Session abcdef12")
    for _ in 0..<60 { model.record(.coreConnected, detail: nil) }
    #expect(model.activity.count == 50)
}

@Test func jitterIsZeroForAMetronome() {
    #expect(CanIdAggregator.periodJitterMs([10, 10, 10]) == 0)
}

@Test func jitterNeedsTwoGaps() {
    #expect(CanIdAggregator.periodJitterMs([]) == nil)
    #expect(CanIdAggregator.periodJitterMs([10]) == nil)
    #expect(CanIdAggregator.periodJitterMs([10, 12]) == 1)
}

@Test func oneDroppedFrameBarelyMovesJitter() {
    // Nine clean 10 ms gaps and one 20 ms gap where a frame went missing.
    let gaps = Array(repeating: 10.0, count: 9) + [20]
    #expect(CanIdAggregator.periodJitterMs(gaps) == 0)
    #expect(CanIdAggregator.periodJitterMs([9, 10, 11, 10, 12]) == 1)
}

@Test func repeatingIdReportsJitter() {
    let frames = [row(0, 0, "0x1", "00"), row(1, 10, "0x1", "00"), row(2, 22, "0x1", "00"), row(3, 30, "0x1", "00")]
    #expect(CanIdAggregator.stats(frames).first?.jitterMs == 2)
}
