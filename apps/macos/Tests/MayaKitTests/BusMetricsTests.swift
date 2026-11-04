import Foundation
@testable import MayaKit
import Testing

@Test func spanAndRateNeedTwoDistinctTimestamps() {
    #expect(BusMetrics.timestampSpanSeconds([]) == nil)
    #expect(BusMetrics.rxRateHz(timestampNs: []) == nil)
    #expect(BusMetrics.rxRateHz(timestampNs: [1_000]) == nil)
    #expect(BusMetrics.rxRateHz(timestampNs: [5_000, 5_000]) == nil)
    #expect(BusMetrics.timestampSpanSeconds([0, 1_000_000_000]) == 1)
}

@Test func rxRateIsFrameCountOverSpan() {
    let stamps = (0..<12).map { UInt64($0) * 1_000_000 }
    let rate = BusMetrics.rxRateHz(timestampNs: stamps)
    #expect(rate != nil)
    #expect(abs((rate ?? 0) - (12.0 / 0.011)) < 1e-6)
}

@Test func nominalBitsMatchClassicalCan() {
    #expect(BusMetrics.nominalBits(dlc: 0, extended: false) == 47)
    #expect(BusMetrics.nominalBits(dlc: 8, extended: false) == 111)
    #expect(BusMetrics.nominalBits(dlc: 8, extended: true) == 131)
    #expect(BusMetrics.nominalBits(dlc: 9, extended: false) == nil)
}

@Test func busLoadUsesBitSumSpanAndBitrate() {
    let samples = [
        CanTrafficSample(timestampNs: 0, dlc: 8, extended: false),
        CanTrafficSample(timestampNs: 1_000_000_000, dlc: 8, extended: false),
    ]
    let load = BusMetrics.busLoad(samples: samples, bitrateBps: 500_000)
    // 2 × 111 bits / 1 s / 500_000 bps
    #expect(load != nil)
    #expect(abs((load ?? 0) - (222.0 / 500_000)) < 1e-12)
}

@Test func busLoadUnavailableWithoutBitrateSpanOrClassicalDlc() {
    let pair = [
        CanTrafficSample(timestampNs: 0, dlc: 8, extended: false),
        CanTrafficSample(timestampNs: 1_000_000, dlc: 8, extended: false),
    ]
    #expect(BusMetrics.busLoad(samples: pair, bitrateBps: nil) == nil)
    #expect(BusMetrics.busLoad(samples: pair, bitrateBps: 0) == nil)
    #expect(BusMetrics.busLoad(samples: [], bitrateBps: 500_000) == nil)
    let sameTime = [
        CanTrafficSample(timestampNs: 10, dlc: 2, extended: false),
        CanTrafficSample(timestampNs: 10, dlc: 2, extended: false),
    ]
    #expect(BusMetrics.busLoad(samples: sameTime, bitrateBps: 500_000) == nil)
    let canFd = [
        CanTrafficSample(timestampNs: 0, dlc: 9, extended: false),
        CanTrafficSample(timestampNs: 1_000_000, dlc: 9, extended: false),
    ]
    #expect(BusMetrics.busLoad(samples: canFd, bitrateBps: 500_000) == nil)
}

@Test func extendedIdChangesLoad() {
    let standard = BusMetrics.busLoad(
        samples: [
            CanTrafficSample(timestampNs: 0, dlc: 0, extended: false),
            CanTrafficSample(timestampNs: 1_000_000_000, dlc: 0, extended: false),
        ],
        bitrateBps: 1_000
    )
    let extended = BusMetrics.busLoad(
        samples: [
            CanTrafficSample(timestampNs: 0, dlc: 0, extended: true),
            CanTrafficSample(timestampNs: 1_000_000_000, dlc: 0, extended: true),
        ],
        bitrateBps: 1_000
    )
    #expect(standard == 94.0 / 1_000)
    #expect(extended == 134.0 / 1_000)
}

@Test func identifierWidthFollowsElevenBitCeiling() {
    #expect(BusMetrics.isExtendedIdentifier("0x7FF") == false)
    #expect(BusMetrics.isExtendedIdentifier("0x800") == true)
    #expect(BusMetrics.isExtendedIdentifier("100") == false)
    #expect(BusMetrics.isExtendedIdentifier("not-an-id") == nil)
    #expect(BusMetrics.isExtendedIdentifier("  0x1A0 ") == false)
}

@Test func mqbIdleShapeMatchesHandCalculation() {
    let samples = (0..<12).map { index in
        CanTrafficSample(timestampNs: UInt64(index) * 1_000_000, dlc: 8, extended: false)
    }
    let load = BusMetrics.busLoad(samples: samples, bitrateBps: 500_000)
    let expected = (12.0 * 111.0) / 0.011 / 500_000
    #expect(load != nil)
    #expect(abs((load ?? 0) - expected) < 1e-9)
}
