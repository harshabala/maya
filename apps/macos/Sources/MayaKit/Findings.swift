import Foundation

public enum InsightLevel: String, Decodable, Sendable {
    case watch, confirmed

    /// Watch findings are unconfirmed and must say so (ADR-016).
    public var label: String { self == .watch ? "Watch" : "Confirmed" }
    public var explanation: String {
        switch self {
        case .watch: return "Raised on the first sign of drift. Not yet confirmed: it is dropped if the drift does not continue."
        case .confirmed: return "The drift continued for further trips after it was first raised."
        }
    }
}

public struct InsightBand: Decodable, Equatable, Sendable {
    public var p5: Double
    public var median: Double
    public var p95: Double
    public var sigma: Double
}

public struct InsightEvidence: Decodable, Equatable, Identifiable, Sendable {
    public var trip: Int
    public var regime: String
    public var tStartS: Double
    public var tEndS: Double
    public var samples: Int
    public var median: Double
    public var id: String { "\(trip)-\(regime)" }
}

public struct InsightAnomaly: Decodable, Equatable, Identifiable, Sendable {
    public var signal: String
    public var signalName: String
    public var unit: String?
    public var unitKnown: Bool
    public var regime: String
    public var direction: String
    public var level: InsightLevel
    public var band: InsightBand
    /// The trip median when the alarm was raised, not the value now.
    public var recentMedian: Double
    /// The newest trip's median: where the signal is now.
    public var latestMedian: Double
    public var onsetTrip: Int
    public var alarmTrip: Int
    public var evidence: [InsightEvidence]
    public var id: String { "\(signal)-\(regime)" }

    /// A value in this signal's unit through the app's `Reading` formatting. A value whose unit
    /// is unknown says so; it is never a bare number.
    public func formatted(_ value: Double) -> String {
        guard unitKnown, let unit, !unit.isEmpty else {
            return "\(value.formatted(.number.precision(.fractionLength(1)))) (unit unknown)"
        }
        return Reading(value: value, unit: unit, provenance: .replay).displayText
    }

    public var bandText: String {
        "\(signalName), \(regime): usual range \(formatted(band.p5)) to \(formatted(band.p95)), now \(formatted(latestMedian))."
    }

    public func evidenceText(_ e: InsightEvidence) -> String {
        let t = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(1))
        return "Trip \(e.trip), \(regime): window \(e.tStartS.formatted(t)) s to \(e.tEndS.formatted(t)) s, \(e.samples) samples, median \(formatted(e.median))"
    }
}

public struct InsightFinding: Decodable, Equatable, Identifiable, Sendable {
    public var id: String
    public var level: InsightLevel
    public var sentence: String
    public var rule: String
    public var firstTrip: Int
    public var alarmTrip: Int
    public var confirmTrips: Int
    public var anomalies: [InsightAnomaly]

    /// The signals behind the finding, once each, in the order they were found.
    public var signalNames: [String] {
        var seen: [String] = []
        for a in anomalies where !seen.contains(a.signalName) { seen.append(a.signalName) }
        return seen
    }
}

public struct InsightReport: Decodable, Equatable, Sendable {
    public var synthetic: Bool
    public var sourceLabel: String
    public var tripsAnalysed: Int
    public var droppedWatches: Int
    /// Further trips a drift must hold for before a watch is confirmed.
    public var confirmTrips: Int
    public var traces: [SensorTrace]
    public var findings: [InsightFinding]
}

extension CoreClient {
    /// Synthetic demo trips only. The app has no decoded trips from the car to send.
    public func insightDemo() throws -> InsightReport {
        try call("insight.find", params: ["demo": true])
    }
}

/// What Home may show. Findings appear only from labelled synthetic demo trips the owner
/// switched on; with no decoded signals from the car there is nothing else to show.
public enum FindingsPresentation {
    public static let emptyReason = "No findings yet: Maya has no decoded signals from the car."
    public static let demoMarker = "Demo data"

    public static func visible(report: InsightReport?, demoEnabled: Bool) -> [InsightFinding] {
        guard demoEnabled, let report, report.synthetic else { return [] }
        return report.findings
    }
}
