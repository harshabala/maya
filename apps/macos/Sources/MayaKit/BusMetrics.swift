import Foundation

/// One received classical CAN frame, reduced to what traffic math needs.
public struct CanTrafficSample: Equatable, Sendable {
    public var timestampNs: UInt64
    public var dlc: UInt8
    /// True for a 29-bit identifier. Classical CAN only; CAN FD is not estimated.
    public var extended: Bool

    public init(timestampNs: UInt64, dlc: UInt8, extended: Bool) {
        self.timestampNs = timestampNs
        self.dlc = dlc
        self.extended = extended
    }
}

/// RX rate and bus load from a loaded frame list. No network and no adapter.
///
/// Frame length is the nominal ISO 11898-1 classical length with no bit stuffing,
/// including the 3-bit interframe space: 47 + 8×DLC for an 11-bit id, 67 + 8×DLC
/// for a 29-bit id. Stuffing is not visible in the log, so this is a lower bound.
public enum BusMetrics {
    /// Seconds from the earliest timestamp to the latest. Nil when fewer than
    /// two distinct timestamps exist, so a rate cannot be invented.
    public static func timestampSpanSeconds(_ timestamps: [UInt64]) -> Double? {
        guard let earliest = timestamps.min(), let latest = timestamps.max(), latest > earliest else {
            return nil
        }
        return Double(latest - earliest) / 1_000_000_000
    }

    /// Intervals divided by the timestamp span, in hertz.
    /// N timestamps make N−1 intervals, so the rate is (count − 1) / span.
    /// Nil when the span is missing.
    public static func rxRateHz(timestampNs: [UInt64]) -> Double? {
        guard timestampNs.count >= 2, let span = timestampSpanSeconds(timestampNs), span > 0 else {
            return nil
        }
        return Double(timestampNs.count - 1) / span
    }

    /// Nominal unstuffed classical CAN length. Nil when DLC is outside 0...8.
    public static func nominalBits(dlc: UInt8, extended: Bool) -> Int? {
        guard dlc <= 8 else { return nil }
        let overhead = extended ? 67 : 47
        return overhead + Int(dlc) * 8
    }

    /// Bits of every frame except the one that closes the span, divided by the
    /// span and the bitrate. The last frame ends the window, so it is not inside
    /// it. Returns a fraction of the bitrate (0.25 is 25%). Nil when the span,
    /// the bitrate, or any counted frame length is unknown. A zero bitrate is
    /// unknown. Samples are ordered by timestamp; array order does not matter.
    public static func busLoad(samples: [CanTrafficSample], bitrateBps: UInt64?) -> Double? {
        guard let bitrateBps, bitrateBps > 0 else { return nil }
        guard samples.count >= 2 else { return nil }
        let ordered = samples.sorted { $0.timestampNs < $1.timestampNs }
        guard let span = timestampSpanSeconds(ordered.map(\.timestampNs)), span > 0 else { return nil }
        var bits = 0
        for sample in ordered.dropLast() {
            guard let frameBits = nominalBits(dlc: sample.dlc, extended: sample.extended) else {
                return nil
            }
            bits += frameBits
        }
        return Double(bits) / span / Double(bitrateBps)
    }

    /// 11-bit ids are at most 0x7FF. Nil when the id is not hexadecimal,
    /// so the caller does not guess a length.
    public static func isExtendedIdentifier(_ arbitrationId: String) -> Bool? {
        var hex = arbitrationId.trimmingCharacters(in: .whitespacesAndNewlines)
        if hex.lowercased().hasPrefix("0x") {
            hex.removeFirst(2)
        }
        guard !hex.isEmpty, let value = UInt64(hex, radix: 16) else { return nil }
        return value > 0x7FF
    }
}
