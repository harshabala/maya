import Foundation

/// The core's own working for one signal in one driving condition, trip by trip.
public struct SensorTrace: Decodable, Equatable, Identifiable, Sendable {
    public struct Band: Decodable, Equatable, Sendable {
        public var p5: Double
        public var median: Double
        public var p95: Double

        public func contains(_ value: Double) -> Bool { value >= p5 && value <= p95 }
    }

    public struct Point: Decodable, Equatable, Identifiable, Sendable {
        public var trip: Int
        public var median: Double
        public var samples: Int
        /// The share of the alarm limit reached. It passes 1 exactly when a watch is raised.
        public var evidence: Double
        /// The middle of this trip and the ten before it: the long-term trend as it was known
        /// on the day.
        public var trend: Double
        public var id: Int { trip }
    }

    public struct Event: Decodable, Equatable, Sendable {
        public enum Kind: String, Decodable, Sendable {
            case learned, onset, watch, confirmed, dropped
        }

        public var trip: Int
        public var kind: Kind
    }

    /// Whether the sensors that see the same thing moved as well.
    public struct CrossCheck: Decodable, Equatable, Sendable {
        public enum Reading: String, Decodable, Sendable {
            /// Too early to say.
            case unclear
            /// Only this sensor moved, which points to the sensor.
            case alone
            /// Another sensor moved too, which points to the car.
            case together
        }

        public struct Partner: Decodable, Equatable, Sendable {
            public var signal: String
            public var signalName: String
            public var because: String?
        }

        public struct Dated: Decodable, Equatable, Sendable {
            public var trip: Int
            public var reading: Reading
        }

        public var partners: [Partner]
        public var readings: [Dated]
    }

    public var signal: String
    public var signalName: String
    public var unit: String?
    public var regime: String
    /// The finding this led to, if any.
    public var finding: String?
    public var baselineTrips: Int
    public var band: Band
    public var points: [Point]
    /// Change per 100 trips since the drift began. `nil` with no open drift.
    public var per100Trips: Double?
    public var cross: CrossCheck?
    public var events: [Event]
    public var id: String { "\(signal)-\(regime)" }

    /// One number per trip, rather than samples taken in one driving condition.
    public var isWholeTrip: Bool { regime == "whole trip" }
    public var lastTrip: Int { points.last?.trip ?? 0 }

    /// Trip medians through the app's `Reading` formatting, with their unit or a plain
    /// statement that it is unknown.
    public func formatted(_ value: Double) -> String {
        guard let unit, !unit.isEmpty else {
            return "\(value.formatted(.number.precision(.fractionLength(1)))) (unit unknown)"
        }
        // Nobody reads a warm-up in hundreds of seconds.
        if unit == "s", value >= 120 {
            let whole = Int(value.rounded())
            return "\(whole / 60) min \(whole % 60) s"
        }
        return Reading(value: value, unit: unit, provenance: .replay).displayText
    }

    public func point(asOf trip: Int) -> Point? { points.last { $0.trip <= trip } }

    /// What the other sensors said once `trip` was over. `nil` when there was nothing to check.
    public func crossReading(asOf trip: Int) -> CrossCheck.Reading? {
        cross?.readings.last { $0.trip <= trip }?.reading
    }

    /// What Maya had concluded once `trip` was over.
    public func verdict(asOf trip: Int) -> SensorVerdict {
        switch events.last(where: { $0.trip <= trip && $0.kind != .onset })?.kind {
        case nil: return .learning
        case .watch: return .watch
        case .confirmed: return .confirmed
        case .learned, .dropped, .onset: return .steady
        }
    }
}

public enum SensorVerdict: String, Comparable, Decodable, Sendable {
    case steady, learning, watch, confirmed

    private var rank: Int {
        switch self {
        case .steady: return 0
        case .learning: return 1
        case .watch: return 2
        case .confirmed: return 3
        }
    }

    public static func < (a: SensorVerdict, b: SensorVerdict) -> Bool { a.rank < b.rank }

    public var label: String {
        switch self {
        case .steady: return "Steady"
        case .learning: return "Learning"
        case .watch: return "Checking"
        case .confirmed: return "Drifting"
        }
    }

    public var icon: IconName {
        switch self {
        case .steady: return .checkCircle
        case .learning: return .hourglass
        case .watch: return .eye
        case .confirmed: return .warning
        }
    }
}

/// One signal with its trace in each driving condition, the most advanced condition first.
public struct Sensor: Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var traces: [SensorTrace]

    public var lastTrip: Int { traces.map(\.lastTrip).max() ?? 0 }
    public var latest: SensorVerdict { verdict(asOf: lastTrip) }

    public func verdict(asOf trip: Int) -> SensorVerdict {
        traces.map { $0.verdict(asOf: trip) }.max() ?? .learning
    }

    /// Grouped by signal. Sensors that need attention come first, then by name.
    public static func all(_ traces: [SensorTrace]) -> [Sensor] {
        Dictionary(grouping: traces, by: \.signal)
            .map { signal, group in
                Sensor(id: signal, name: group[0].signalName, traces: group.sorted {
                    let (a, b) = ($0.verdict(asOf: $0.lastTrip), $1.verdict(asOf: $1.lastTrip))
                    if a != b { return a > b }
                    // Among equals, one that another sensor can speak to says the most.
                    if ($0.cross == nil) != ($1.cross == nil) { return $0.cross != nil }
                    return $0.regime < $1.regime
                })
            }
            .sorted { $0.latest == $1.latest ? $0.name < $1.name : $0.latest > $1.latest }
    }
}

/// Why the owner set a finding aside.
public enum SetAsideReason: String, CaseIterable, Sendable {
    case load = "I was towing or carrying a load"
    case fixed = "It has been fixed"
    case known = "I know about it"
}
