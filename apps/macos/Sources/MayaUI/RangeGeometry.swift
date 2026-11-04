import Foundation

public struct RangeBand: Equatable, Sendable {
    public var low: Double
    public var high: Double

    public init(low: Double, high: Double) {
        self.low = min(low, high)
        self.high = max(low, high)
    }
}

/// Where a reading sits on a labelled bar. No bands means no domain, so the bar stays empty.
public enum RangeGeometry {
    public static func domain(oem: RangeBand?, personal: RangeBand?) -> (low: Double, high: Double)? {
        var lows: [Double] = []
        var highs: [Double] = []
        if let oem {
            lows.append(oem.low)
            highs.append(oem.high)
        }
        if let personal {
            lows.append(personal.low)
            highs.append(personal.high)
        }
        guard let low = lows.min(), let high = highs.max(), high > low else { return nil }
        return (low, high)
    }

    /// 0 at `low`, 1 at `high`, clamped. Nil when the span is empty.
    public static func fraction(value: Double, low: Double, high: Double) -> Double? {
        guard high > low else { return nil }
        let raw = (value - low) / (high - low)
        return min(1, max(0, raw))
    }
}
