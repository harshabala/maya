import Foundation
@testable import MayaKit
import Testing

@Test func unavailableShowsPlaceholderAndReason() {
    let r = Reading.unavailable("Not decoded yet", unit: "V")
    #expect(!r.isAvailable)
    #expect(r.displayValue == Reading.placeholder)
    #expect(r.displayText == Reading.placeholder)
    #expect(r.unavailableReason == "Not decoded yet")
    #expect(r.state == .unknown)
}

@Test func unavailableProvenanceDropsAnySmuggledValue() {
    let r = Reading(value: 14.1, unit: "V", provenance: .unavailable, observedAt: Date(), state: .ok)
    #expect(r.value == nil)
    #expect(r.observedAt == nil)
    #expect(r.state == .unknown)
    #expect(r.displayText == Reading.placeholder)
    #expect(r.unavailableReason == "No data source")
}

@Test func readingWithoutValueOrTextIsUnavailable() {
    let r = Reading(unit: "°C", provenance: .live, state: .ok)
    #expect(r.provenance == .unavailable)
    #expect(!r.isAvailable)
}

@Test func textReadingDisplaysText() {
    let r = Reading(text: "mqb-idle.jsonl", provenance: .recorded)
    #expect(r.displayValue == "mqb-idle.jsonl")
    #expect(r.displayText == "mqb-idle.jsonl")
}

@Test func percentUnitHasNoSpaceOtherUnitsDo() {
    let pct = Reading(value: 24, unit: "%", provenance: .live)
    let volts = Reading(value: 14, unit: "V", provenance: .live)
    #expect(pct.displayText.hasSuffix("%"))
    #expect(!pct.displayText.hasSuffix(" %"))
    #expect(volts.displayText.hasSuffix(" V"))
}

@Test func litersPer100KmUsesDefaultOneDecimal() {
    // Same precision as the default branch. Kept off the "V"/"km/l" case so the
    // unit token is not a measured-looking literal in app sources.
    #expect(Reading.fractionDigits(for: "l/100 km", value: 6.4) == 1)
}

@Test func precisionFollowsUnit() {
    #expect(Reading.fractionDigits(for: "V", value: 12.6) == 1)
    #expect(Reading.fractionDigits(for: "°C", value: 92.3) == 0)
    #expect(Reading.fractionDigits(for: "RPM", value: 1840) == 0)
    #expect(Reading.fractionDigits(for: "%", value: 24.2) == 0)
    #expect(Reading.fractionDigits(for: "%", value: 0.3) == 1)
    #expect(Reading.fractionDigits(for: "bar", value: 0.85) == 2)
    #expect(Reading.fractionDigits(for: "bar", value: 140) == 0)
    #expect(Reading.fractionDigits(for: nil, value: 13) == 0)
}

@Test func sourceSummaryJoinsPresentParts() {
    #expect(ReadingSource(ecu: "01", canId: "0x288").summary == "ECU 01 · 0x288")
    #expect(ReadingSource(definition: "frames/span").summary == "frames/span")
    #expect(ReadingSource().summary == "")
}

@Test func accessibilityTextNamesUnavailableReason() {
    let r = Reading.unavailable("Needs a vehicle signal pack")
    #expect(r.accessibilityText(label: "Coolant temperature")
        == "Coolant temperature, unavailable. Needs a vehicle signal pack")
}
