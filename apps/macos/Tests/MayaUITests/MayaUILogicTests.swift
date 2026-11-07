import Foundation
import MayaKit
import SwiftUI
@testable import MayaUI
import Testing

@Test @MainActor func valueViewRendersWithoutAnAppModel() {
    let view = ValueView(
        reading: Reading.unavailable("No frames loaded", unit: "Hz"),
        label: "CAN RX rate"
    )
    .frame(width: 220, height: 80)
    let renderer = ImageRenderer(content: view)
    #expect(renderer.nsImage != nil)
}

@Test func recordedAgeUsesHoursMinutesAndDays() {
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    #expect(RecordedAge.suffix(from: nil, now: now) == nil)
    #expect(RecordedAge.suffix(from: now.addingTimeInterval(-10), now: now) == "· just now")
    #expect(RecordedAge.suffix(from: now.addingTimeInterval(-90), now: now) == "· 1m ago")
    #expect(RecordedAge.suffix(from: now.addingTimeInterval(-3 * 3_600), now: now) == "· 3h ago")
    #expect(RecordedAge.suffix(from: now.addingTimeInterval(-2 * 86_400), now: now) == "· 2d ago")
}

@Test func rangeStaysEmptyWithoutBands() {
    #expect(RangeGeometry.domain(oem: nil, personal: nil) == nil)
    let point = RangeBand(low: 12, high: 12)
    #expect(RangeGeometry.domain(oem: point, personal: nil) == nil)
}

@Test func rangeFractionFollowsTheBandSpan() {
    let domain = RangeGeometry.domain(oem: RangeBand(low: 10, high: 20), personal: RangeBand(low: 12, high: 14))
    #expect(domain?.low == 10)
    #expect(domain?.high == 20)
    #expect(RangeGeometry.fraction(value: 15, low: 10, high: 20) == 0.5)
    #expect(RangeGeometry.fraction(value: 0, low: 10, high: 20) == 0)
    #expect(RangeGeometry.fraction(value: 30, low: 10, high: 20) == 1)
    #expect(RangeGeometry.fraction(value: 12, low: 12, high: 12) == nil)
}
