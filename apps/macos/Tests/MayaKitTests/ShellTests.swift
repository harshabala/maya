import Foundation
@testable import MayaKit
import Testing

private func decodeProfile(_ json: String) throws -> VehicleRecord {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(VehicleRecord.self, from: Data(json.utf8))
}

@Test func decodesAFullVehicleProfile() throws {
    let json = """
    {
      "id": "maya",
      "nickname": "Maya",
      "vin": null,
      "make": "Skoda",
      "model": "Octavia",
      "generation": "III / 5E",
      "model_year": 2018,
      "trim": "L&K",
      "engine": "1.8 TSI",
      "transmission": "7-speed DSG / DQ200 family",
      "platform": "MQB",
      "profile_kind": "maya",
      "supported": true
    }
    """
    let profile = try decodeProfile(json)
    #expect(profile.nickname == "Maya")
    #expect(profile.make == "Skoda")
    #expect(profile.model == "Octavia")
    #expect(profile.generation == "III / 5E")
    #expect(profile.modelYear == 2018)
    #expect(profile.engine == "1.8 TSI")
    #expect(profile.transmission == "7-speed DSG / DQ200 family")
    #expect(profile.platform == "MQB")
    #expect(profile.profileKind == "maya")
}

@Test func decodesASparseVehicleProfile() throws {
    let profile = try decodeProfile(#"{"nickname":"Spare"}"#)
    #expect(profile.nickname == "Spare")
    #expect(profile.make == nil)
    #expect(profile.model == nil)
    #expect(profile.generation == nil)
    #expect(profile.modelYear == nil)
    #expect(profile.engine == nil)
    #expect(profile.transmission == nil)
    #expect(profile.platform == nil)
    #expect(profile.profileKind == nil)
}

@Test @MainActor func nullProfileFieldsAreUnavailableReadings() {
    let model = AppModel()
    #expect(model.engineReading.unavailableReason == "Service offline")
    model.applyVehicle(VehicleRecord(nickname: "Spare"))
    #expect(model.nicknameReading.text == "Spare")
    #expect(model.nicknameReading.provenance == .reference)
    #expect(model.engineReading.provenance == .unavailable)
    #expect(model.engineReading.unavailableReason == AppModel.profileMissing)
    #expect(model.transmissionReading.unavailableReason == AppModel.profileMissing)
    #expect(model.modelYearReading.unavailableReason == AppModel.profileMissing)
    model.ipcState = .connected
    model.applyVehicle(nil)
    #expect(model.nicknameReading.unavailableReason == "Not connected")
    model.ipcState = .error("maya-daemon is not running")
    #expect(model.nicknameReading.unavailableReason == "Service offline")
}

@Test func sidebarShowsOnlyPagesWithSomethingOnThem() {
    let shown = SidebarItem.sidebarEntries(developerMode: false).map(\.item)
    #expect(shown == [
        .overview, .health, .insights, .liveData, .observability,
        .faults, .diagnostics, .twin, .modules,
        .planned, .settings,
    ])
    let developer = SidebarItem.sidebarEntries(developerMode: true).map(\.item)
    #expect(developer == shown + [.replay])
    #expect(SidebarItem.faults.displayLabel == "Faults")
    #expect(SidebarItem.liveData.displayLabel == "Live")
    #expect(Set(SidebarItem.allCases.map(\.icon)).count == SidebarItem.allCases.count, "no two pages share an icon")
}

@Test func bytesAreSpacedInPairs() {
    #expect(spacedBytes("22F187") == "22 F1 87")
    #expect(spacedBytes("22F") == "22 F")
    #expect(spacedBytes("") == "")
}

@Test func paletteFiltersAndKeepsAskLast() {
    let destinations = SidebarItem.sidebarEntries(developerMode: false)
    let fixtures = ["/tmp/mqb-idle.jsonl", "/tmp/other.jsonl"]
    let all = PaletteCommands.list(destinations: destinations, fixtures: fixtures, query: "", streamPaused: false)
    #expect(all.last?.action == .ask(""))
    #expect(all.contains { $0.title == "mqb-idle.jsonl" && $0.subtitle == "Load replay fixture" })
    #expect(all.contains { $0.title == "Pause stream" })

    let health = PaletteCommands.list(destinations: destinations, fixtures: fixtures, query: "hlth", streamPaused: false)
    #expect(health.map(\.title).contains("Health"))
    #expect(!health.map(\.title).contains("Modules"))
    #expect(health.last?.title == "Ask Maya: hlth")

    let none = PaletteCommands.list(destinations: destinations, fixtures: fixtures, query: "zzzz", streamPaused: true)
    #expect(none.count == 1)
    #expect(none[0].title == "Ask Maya: zzzz")
    #expect(CommandMatch.score(query: "xyz", text: "Health") == nil)
}

@Test @MainActor func inspectingAReadingOpensTheInspector() {
    let model = AppModel()
    #expect(!model.rightColumnVisible, "closed until something is inspected")
    model.inspect(.rxRate, label: "CAN RX rate")
    #expect(model.inspected?.label == "CAN RX rate")
    #expect(model.inspected?.key == .rxRate)
    #expect(model.inspectedReading?.provenance == .unavailable)
    #expect(model.rightColumnMode == .inspector)
    #expect(model.rightColumnVisible)
    model.showAsk(query: "what is coolant")
    #expect(model.rightColumnMode == .ask)
    #expect(model.copilotMessages.contains { $0.sender == "user" && $0.text == "what is coolant" })
    let maya = model.copilotMessages.filter { $0.sender == "maya" }.map(\.text)
    #expect(maya == [AppModel.observingIntroduction, AppModel.honestAssistantReply])
}

@Test @MainActor func inspectorFollowsRxRateWhenTheFixtureChanges() {
    let model = AppModel()
    model.inspect(.rxRate, label: "CAN RX rate")
    #expect(model.inspectedReading?.provenance == .unavailable)

    func load(name: String, gapNs: UInt64) {
        let status = CaptureStatus(
            active: false,
            mode: "replay",
            sourceKind: "replay",
            sessionId: nil,
            frameCount: 2,
            transmitting: false,
            listenOnly: true,
            logSha256: nil
        )
        let views = [
            FrameView(timestampNs: 0, arbitrationId: "0x100", dlc: 8, dataHex: "00", direction: "rx"),
            FrameView(timestampNs: gapNs, arbitrationId: "0x100", dlc: 8, dataHex: "00", direction: "rx"),
        ]
        model.applyReplay(status: status, views: views, name: name, bitrateBps: 500_000)
    }

    load(name: "slow.jsonl", gapNs: 2_000_000)
    let slow = model.inspectedReading?.value
    load(name: "fast.jsonl", gapNs: 1_000_000)
    let fast = model.inspectedReading?.value
    #expect(slow != fast)
    #expect(model.inspected?.key == .rxRate)
    #expect(model.inspectedReading == model.rxRate)
    #expect(model.loadedFixtureName == "fast.jsonl")
}
