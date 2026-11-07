import Foundation

/// Everything the CAN Monitor knows about one arbitration ID, computed from held frames.
/// Counted and timed only: nothing here decodes what the bytes mean.
public struct CanIdStats: Identifiable, Equatable, Sendable {
    public var id: String
    public var count: Int
    /// Frames per second for this ID: (count − 1) / its own span. Nil below two frames.
    public var rateHz: Double?
    /// Mean gap between consecutive frames, in milliseconds. Nil below two frames.
    public var periodMs: Double?
    /// How irregular the gaps are, in milliseconds. Nil below three frames.
    public var jitterMs: Double?
    public var lastTimestampNs: UInt64
    /// Bytes of the most recent payload.
    public var lastPayload: [UInt8]
    /// Byte positions that differ between the last two payloads. Empty below two frames.
    public var changedInLast: Set<Int>
    /// For each byte position, how many consecutive-frame changes it has seen.
    public var changeCounts: [Int]

    public init(
        id: String,
        count: Int,
        rateHz: Double?,
        periodMs: Double?,
        jitterMs: Double?,
        lastTimestampNs: UInt64,
        lastPayload: [UInt8],
        changedInLast: Set<Int>,
        changeCounts: [Int]
    ) {
        self.id = id
        self.count = count
        self.rateHz = rateHz
        self.periodMs = periodMs
        self.jitterMs = jitterMs
        self.lastTimestampNs = lastTimestampNs
        self.lastPayload = lastPayload
        self.changedInLast = changedInLast
        self.changeCounts = changeCounts
    }
}

public enum CanIdAggregator {
    /// One entry per arbitration ID, ordered by ID. Frames are sorted by time first,
    /// so the result does not depend on capture order.
    public static func stats(_ frames: [FrameRow]) -> [CanIdStats] {
        let grouped = Dictionary(grouping: frames, by: \.arbitrationId)
        return grouped.map { id, rows in
            let sorted = rows.sorted { $0.timestampNs < $1.timestampNs }
            let stamps = sorted.map(\.timestampNs)
            let intervalsMs = zip(stamps.dropFirst(), stamps).map { Double($0 - $1) / 1_000_000 }
            let spanSeconds = Double((stamps.last ?? 0) - (stamps.first ?? 0)) / 1_000_000_000
            let rate = sorted.count >= 2 && spanSeconds > 0 ? Double(sorted.count - 1) / spanSeconds : nil
            let period = intervalsMs.isEmpty ? nil : intervalsMs.reduce(0, +) / Double(intervalsMs.count)

            let payloads = sorted.map { bytes(fromHex: $0.dataHex) }
            let width = payloads.map(\.count).max() ?? 0
            var counts = Array(repeating: 0, count: width)
            for (previous, next) in zip(payloads, payloads.dropFirst()) {
                for index in 0..<width where byte(previous, index) != byte(next, index) {
                    counts[index] += 1
                }
            }
            var changed: Set<Int> = []
            if payloads.count >= 2 {
                let previous = payloads[payloads.count - 2]
                let last = payloads[payloads.count - 1]
                changed = Set((0..<width).filter { byte(previous, $0) != byte(last, $0) })
            }

            return CanIdStats(
                id: id,
                count: sorted.count,
                rateHz: rate,
                periodMs: period,
                jitterMs: periodJitterMs(intervalsMs),
                lastTimestampNs: stamps.last ?? 0,
                lastPayload: payloads.last ?? [],
                changedInLast: changed,
                changeCounts: counts
            )
        }
        .sorted { $0.id < $1.id }
    }

    /// How irregular an ID's frame spacing is: the median absolute deviation of its gaps
    /// from their median, in milliseconds. One dropped frame (a double-length gap) barely
    /// moves it, unlike a standard deviation or a max − min range; the same robust style
    /// as the personal baselines in PRD §7. Nil below two gaps (three frames).
    public static func periodJitterMs(_ intervalsMs: [Double]) -> Double? {
        guard intervalsMs.count >= 2 else { return nil }
        let center = median(intervalsMs)
        return median(intervalsMs.map { abs($0 - center) })
    }

    static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        let mid = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
    }

    /// "AA 01 00…" or "AA0100…" into bytes. Odd trailing nibbles and non-hex pairs are dropped.
    public static func bytes(fromHex hex: String) -> [UInt8] {
        let clean = hex.filter { !$0.isWhitespace }
        var result: [UInt8] = []
        var index = clean.startIndex
        while index < clean.endIndex, let next = clean.index(index, offsetBy: 2, limitedBy: clean.endIndex) {
            if let value = UInt8(clean[index..<next], radix: 16) {
                result.append(value)
            }
            index = next
        }
        return result
    }

    private static func byte(_ payload: [UInt8], _ index: Int) -> UInt8? {
        index < payload.count ? payload[index] : nil
    }
}
