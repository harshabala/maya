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
    #expect(model.engineReading.unavailableReason == "Not connected")
    model.applyVehicle(VehicleRecord(nickname: "Spare"))
    #expect(model.nicknameReading.text == "Spare")
    #expect(model.nicknameReading.provenance == .reference)
    #expect(model.engineReading.provenance == .unavailable)
    #expect(model.engineReading.unavailableReason == AppModel.profileMissing)
    #expect(model.transmissionReading.unavailableReason == AppModel.profileMissing)
    #expect(model.modelYearReading.unavailableReason == AppModel.profileMissing)
    model.applyVehicle(nil)
    #expect(model.nicknameReading.unavailableReason == "Not connected")
}

@Test func sidebarHidesFeaturesChangesAndResearch() {
    let shown = SidebarItem.sidebarEntries(developerMode: false).map(\.item)
    #expect(shown.first == .overview)
    #expect(shown.contains(.faults))
    #expect(shown.contains(.insights))
    #expect(shown.contains(.trips))
    #expect(shown.contains(.library))
    #expect(!shown.contains(.features))
    #expect(!shown.contains(.changes))
    #expect(!shown.contains(.research))
    #expect(!shown.contains(.replay))
    let developer = SidebarItem.sidebarEntries(developerMode: true).map(\.item)
    #expect(developer.last == .replay)
    #expect(SidebarItem.faults.displayLabel == "Faults")
    #expect(SidebarItem.insights.displayLabel == "Insights")
    #expect(SidebarItem.research.displayLabel == "Research")
    #expect(SidebarItem.liveData.displayLabel == "Live")
}

@Test func paletteFiltersAndKeepsAskLast() {
    let destinations = SidebarItem.sidebarEntries(developerMode: false)
    let fixtures = ["/tmp/mqb-idle.jsonl", "/tmp/other.jsonl"]
    let all = PaletteCommands.list(destinations: destinations, fixtures: fixtures, query: "", streamPaused: false)
    #expect(all.last?.action == .ask(""))
    #expect(all.contains { $0.title == "Load fixture… mqb-idle.jsonl" })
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
    model.inspect(label: "CAN RX rate", reading: model.rxRate)
    #expect(model.inspected?.label == "CAN RX rate")
    #expect(model.rightColumnMode == .inspector)
    #expect(model.rightColumnVisible)
    model.showAsk(query: "what is coolant")
    #expect(model.rightColumnMode == .ask)
    #expect(model.copilotMessages.contains { $0.sender == "user" && $0.text == "what is coolant" })
    let maya = model.copilotMessages.filter { $0.sender == "maya" }.map(\.text)
    #expect(maya == [AppModel.observingIntroduction, AppModel.honestAssistantReply])
}
