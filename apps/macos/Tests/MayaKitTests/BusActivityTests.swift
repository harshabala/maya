import Foundation
@testable import MayaKit
import Testing

private func frame(_ id: Int, _ ts: UInt64, _ arb: String) -> FrameRow {
    FrameRow(id: id, timestampNs: ts, arbitrationId: arb, dlc: 8, dataHex: "00", direction: "rx")
}

@Test func lanesAreEmptyWithoutFrames() {
    #expect(BusActivity.lanes([]).isEmpty)
    #expect(BusActivity.distinctIds([]) == 0)
}

@Test func lanesSortBusiestFirstThenById() {
    let frames = [
        frame(0, 0, "0x200"),
        frame(1, 10, "0x100"),
        frame(2, 20, "0x200"),
        frame(3, 30, "0x300"),
    ]
    let lanes = BusActivity.lanes(frames)
    #expect(lanes.map(\.id) == ["0x200", "0x100", "0x300"])
    #expect(lanes.first?.offsets == [0, 20.0 / 30.0])
    #expect(lanes.last?.offsets == [1])
    #expect(BusActivity.distinctIds(frames) == 3)
}

@Test func zeroSpanPlacesFramesInTheMiddle() {
    let lanes = BusActivity.lanes([frame(0, 5, "0x1"), frame(1, 5, "0x2")])
    #expect(lanes.allSatisfy { $0.offsets == [0.5] })
}

@Test func lanesAreCapped() {
    let frames = (0..<20).map { frame($0, UInt64($0), String(format: "0x%03X", $0)) }
    #expect(BusActivity.lanes(frames, maxLanes: 12).count == 12)
    #expect(BusActivity.lanes(frames, maxLanes: 0).isEmpty)
}

@Test func greetingFollowsTheHour() {
    #expect(Greeting.text(hour: 6) == "Good morning")
    #expect(Greeting.text(hour: 13) == "Good afternoon")
    #expect(Greeting.text(hour: 21) == "Good evening")
    #expect(Greeting.text(hour: 2) == "Hello")
    #expect(Greeting.text(hour: 0) == "Hello")
    #expect(Greeting.text(hour: 23) == "Good evening")
}

@Test @MainActor func idsSeenIsCountedFromFrames() {
    let model = AppModel()
    #expect(model.idsSeen.provenance == .unavailable)
    #expect(model.distinctIdsCount == 0)
    #expect(model.busLanes.isEmpty)
    model.frames = [frame(0, 0, "0x100"), frame(1, 1, "0x100"), frame(2, 2, "0x200")]
    #expect(model.idsSeen.value == 2)
    #expect(model.distinctIdsCount == 2)
    #expect(model.busLanes.count == 2)
    #expect(model.idsSeen.provenance == .recorded)
    #expect(model.reading(for: .idsSeen) == model.idsSeen)
}

@Test @MainActor func statusLineOnlyStatesWhatTheModelHolds() {
    let model = AppModel()
    model.ipcState = .error("maya-daemon is not running")
    #expect(model.statusLine.contains("isn't responding"))
    model.ipcState = .connecting
    #expect(model.statusLine == "I'm starting up.")
    model.ipcState = .connected
    #expect(model.statusLine.contains("not connected to a car or a recording"))
    model.loadedFixtureName = "mqb-idle.jsonl"
    model.frames = [frame(0, 0, "0x100"), frame(1, 1, "0x200")]
    #expect(model.statusLine == "I'm listening to a synthetic replay of mqb-idle.jsonl, not from this car: 2 frames from 2 IDs. I can't decode signals until I have a signal pack.")
    #expect(model.statusLine.contains("synthetic"))
    #expect(model.statusLine.contains("not from this car"))
    #expect(model.sourceStatus == "Synthetic replay of mqb-idle.jsonl, not from this car")
    #expect(model.footerSource.contains("synthetic"))
    #expect(model.footerSource.contains("not this car"))
    model.loadedFixtureName = "drive.jsonl"
    #expect(!model.statusLine.contains("synthetic"))
    #expect(model.statusLine.contains("replay of drive.jsonl"))
    model.loadedFixtureName = "mqb-idle.jsonl"
    model.frames = [frame(0, 0, "0x100")]
    #expect(model.statusLine.contains("1 frame from 1 ID."))
}
