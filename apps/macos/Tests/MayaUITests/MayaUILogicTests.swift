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

@Test func everyIconHasBothDrawings() {
    for name in IconName.allCases {
        for bold in [false, true] {
            let box = PhosphorCache.path(name, bold: bold).boundingRect
            #expect(box.width > 40 || box.height > 40, "\(name.rawValue) is empty")
            #expect(CGRect(x: 0, y: 0, width: 256, height: 256).insetBy(dx: -1, dy: -1).contains(box), "\(name.rawValue) leaves its square")
        }
    }
}

@Test func iconPathsReadEverySegmentKind() {
    let path = PhosphorCache.parse("M10 20L30 20C30 30 20 40 10 40Z")
    #expect(path.boundingRect.minX == 10)
    #expect(path.contains(CGPoint(x: 15, y: 30)))
    #expect(!path.contains(CGPoint(x: 5, y: 30)))
}
