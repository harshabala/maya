import Foundation
@testable import MayaKit
import Testing

@Test @MainActor func assistantHasOneHonestReply() {
    let model = AppModel()
    #expect(model.copilotMessages.map(\.text) == [AppModel.observingIntroduction])
    model.sendCopilotQuery("what is my fuel economy and battery voltage")
    let maya = model.copilotMessages.filter { $0.sender == "maya" }.map(\.text)
    #expect(maya == [AppModel.observingIntroduction, AppModel.honestAssistantReply])
    #expect(model.copilotMessages.contains { $0.sender == "user" })
}

@Test @MainActor func replayComputesRateAndLoadAndLeavesSignalsUnavailable() {
    let model = AppModel()
    let views = (0..<12).map { index in
        FrameView(
            timestampNs: UInt64(index) * 1_000_000,
            arbitrationId: "0x1A0",
            dlc: 8,
            dataHex: "0000000000000000",
            direction: "rx"
        )
    }
    let status = CaptureStatus(
        active: false,
        mode: "idle",
        sourceKind: "replay",
        sessionId: "session",
        frameCount: 12,
        transmitting: false,
        listenOnly: true,
        logSha256: nil
    )
    model.applyReplay(status: status, views: views, name: "mqb-idle.jsonl", bitrateBps: 500_000)

    #expect(model.sourceLabel == "mqb-idle.jsonl")
    let spacingSeconds = 0.001
    #expect(abs((model.rxRate.value ?? 0) - (1.0 / spacingSeconds)) < 1e-9)
    #expect(model.rxRate.unit == "Hz")
    #expect(model.rxRate.provenance == .replay)
    let expectedPercent = (111.0 / spacingSeconds / 500_000) * 100
    #expect(abs(expectedPercent - 22.2) < 1e-9)
    #expect(abs((model.busLoad.value ?? 0) - expectedPercent) < 1e-6)
    #expect(model.busLoad.provenance == .replay)
    #expect(model.sessionBitrate.value == 500)
    #expect(model.sessionBitrate.provenance == .replay)
    #expect(model.activity.map(\.kind) == [.replayLoaded])
    #expect(!model.batteryVoltage.isAvailable)
    #expect(!model.coolantTemp.isAvailable)
    #expect(!model.oilTemp.isAvailable)
    #expect(!model.activeDtcs.isAvailable)
    #expect(model.batteryVoltage.unavailableReason == AppModel.signalPackReason)
}

@Test @MainActor func unknownBitrateLeavesBusLoadUnavailable() {
    let model = AppModel()
    let views = [
        FrameView(timestampNs: 0, arbitrationId: "0x100", dlc: 8, dataHex: "00", direction: "rx"),
        FrameView(timestampNs: 1_000_000, arbitrationId: "0x100", dlc: 8, dataHex: "00", direction: "rx"),
    ]
    let status = CaptureStatus(
        active: false,
        mode: "idle",
        sourceKind: "replay",
        sessionId: nil,
        frameCount: 2,
        transmitting: false,
        listenOnly: true,
        logSha256: nil
    )
    model.applyReplay(status: status, views: views, name: "fixture.jsonl", bitrateBps: nil)
    #expect(model.rxRate.isAvailable)
    #expect(!model.busLoad.isAvailable)
    #expect(model.busLoad.unavailableReason == "Bitrate is not in the session config")
    #expect(!model.sessionBitrate.isAvailable)
}

@Test @MainActor func disconnectClearsSourceAndTraffic() {
    let model = AppModel()
    let views = [
        FrameView(timestampNs: 0, arbitrationId: "0x100", dlc: 8, dataHex: "00", direction: "rx"),
        FrameView(timestampNs: 2_000_000, arbitrationId: "0x100", dlc: 8, dataHex: "00", direction: "rx"),
    ]
    let status = CaptureStatus(
        active: false,
        mode: "idle",
        sourceKind: "replay",
        sessionId: nil,
        frameCount: 2,
        transmitting: false,
        listenOnly: true,
        logSha256: nil
    )
    model.applyReplay(status: status, views: views, name: "mqb-idle.jsonl", bitrateBps: 500_000)
    model.observabilityMap = ObservabilityMap(
        stage: ObservabilityStage(number: 1, key: "simulated", name: "Simulated", summary: "s"),
        framesSent: 0,
        capture: ObservabilityCapture(sourceKind: "replay", frameCount: 2, firstNs: 0, lastNs: 1),
        signals: [],
        packIssues: []
    )
    model.disconnect()
    #expect(model.observabilityMap == nil)
    #expect(model.sourceLabel == "Not connected")
    #expect(model.frames.isEmpty)
    #expect(!model.rxRate.isAvailable)
    #expect(!model.busLoad.isAvailable)
    #expect(model.moduleMap == nil)
}
