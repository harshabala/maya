import Foundation

/// A way this car is known to fail slowly, and the first sign of it (ADR-021).
public enum WeakSpot: String, CaseIterable, Identifiable, Sendable {
    case gearboxPressure = "gearbox_pressure"
    case clutchWear = "clutch_wear"
    case timingChain = "timing_chain"
    case coolantLeak = "coolant_leak"

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .gearboxPressure: return "Gearbox losing pressure"
        case .clutchWear: return "Clutch wearing out"
        case .timingChain: return "Timing chain stretching"
        case .coolantLeak: return "Coolant leaking away"
        }
    }

    public var firstSign: String {
        switch self {
        case .gearboxPressure: return "Its pump has to start more often to hold the oil pressure."
        case .clutchWear: return "The clutch travels further before it grips."
        case .timingChain: return "The camshaft falls further behind the crankshaft."
        case .coolantLeak: return "The cold level in the tank drops from one look to the next."
        }
    }

    public var whenConfirmed: String {
        switch self {
        case .gearboxPressure: return "Have a workshop test how well the gearbox holds its pressure. If it goes, the car can lose drive."
        case .clutchWear: return "Have a workshop measure the clutches, and plan for new ones before they slip."
        case .timingChain: return "Have a workshop check the chain soon. If it jumps, it can ruin the engine."
        case .coolantLeak: return "Have a workshop pressure-test the cooling system, and check the water pump housing first. Never open the tank while it is hot."
        }
    }

    public var icon: IconName {
        switch self {
        case .gearboxPressure, .clutchWear: return .gearFine
        case .timingChain: return .engine
        case .coolantLeak: return .thermometerSimple
        }
    }

    /// The sensor on the car that shows the sign. None shows a slow coolant leak.
    public var sensorCode: String? {
        switch self {
        case .gearboxPressure: return "G270"
        case .clutchWear: return "G617"
        case .timingChain: return "G40"
        case .coolantLeak: return nil
        }
    }
}

/// One look at the coolant tank with the engine cold. 0 is the MIN mark and 100 the MAX mark.
public struct TankCheck: Codable, Equatable, Sendable {
    public var date: Date
    public var level: Double
    /// Filled up just before this reading, so Maya compares afresh from here.
    public var toppedUp: Bool

    public init(date: Date, level: Double, toppedUp: Bool) {
        self.date = date
        self.level = level
        self.toppedUp = toppedUp
    }
}

public struct FailureReport: Decodable, Equatable, Sendable {
    public struct TripsLeft: Decodable, Equatable, Sendable {
        public var low: Int
        /// `nil` when it may never get there.
        public var high: Int?
    }

    public struct Watch: Decodable, Equatable, Sendable {
        public var key: String
        public var state: SensorVerdict
        public var trace: SensorTrace
        /// Only for the made-up car: nobody knows where the real part gives up.
        public var tripsLeft: TripsLeft?
    }

    public struct Tank: Decodable, Equatable, Sendable {
        public struct Check: Decodable, Equatable, Sendable {
            public var day: Int
            public var level: Double
            public var toppedUp: Bool
        }

        public var state: SensorVerdict?
        public var checks: [Check]
    }

    /// How the watch did over many made-up cars.
    public struct Score: Decodable, Equatable, Sendable {
        public var runs: Int
        public var caught: Int
        public var notice: Double
        public var noticePoor: Double
    }

    public struct Healthy: Decodable, Equatable, Sendable {
        public var cars: Int
        public var alarmed: Int
    }

    public struct Drills: Decodable, Equatable, Sendable {
        public var failures: [String: Score]
        public var alreadyWorn: [String: Score]
        public var healthy: Healthy
        public var tank: Score
        public var tankHealthy: Healthy
    }

    public var synthetic: Bool
    public var sourceLabel: String
    public var watches: [Watch]
    public var tank: Tank
    public var drills: Drills

    public func watch(_ spot: WeakSpot) -> Watch? { watches.first { $0.key == spot.rawValue } }

    /// `nil` when there is nothing to judge from yet.
    public func state(_ spot: WeakSpot) -> SensorVerdict? {
        spot == .coolantLeak ? tank.state : watch(spot)?.state
    }

    public func score(_ spot: WeakSpot) -> Score? {
        spot == .coolantLeak ? drills.tank : drills.failures[spot.rawValue]
    }
}

extension CoreClient {
    public func failures(demo: Bool, tank: [TankCheck]) throws -> FailureReport {
        if demo { return try call("failure.watch", params: ["demo": true]) }
        let first = tank.first?.date ?? .now
        let checks: [[String: Any]] = tank.map {
            let days = Calendar.current.dateComponents([.day], from: first, to: $0.date).day ?? 0
            return ["day": max(days, 0), "level": $0.level, "topped_up": $0.toppedUp]
        }
        return try call("failure.watch", params: ["tank": checks])
    }
}

/// The words for one weak spot, kept apart from the view so they can be tested.
public struct WeakSpotStory: Identifiable, Sendable {
    public var id: WeakSpot { spot }
    public var spot: WeakSpot
    public var report: FailureReport

    public init(spot: WeakSpot, report: FailureReport) {
        self.spot = spot
        self.report = report
    }

    public var label: String {
        switch report.state(spot) {
        case nil: return spot == .coolantLeak ? "Needs a look" : "Needs the adapter"
        case .steady: return "No sign of it"
        case .learning: return "Learning"
        case .watch: return spot == .coolantLeak ? "Look again" : "Checking"
        case .confirmed: return "Early sign"
        }
    }

    /// One line for Home. A single low reading is not yet a leak, so it is not called one.
    public var headline: String {
        let subject = spot == .coolantLeak && report.tank.state == .watch ? "Coolant tank" : spot.name
        return "\(subject). \(conclusion)"
    }

    public var conclusion: String {
        if spot == .coolantLeak { return tankConclusion }
        guard let watch = report.watch(spot), let last = watch.trace.points.last else {
            return "I can't see this one yet."
        }
        let now = watch.trace.formatted(last.trend), usual = watch.trace.formatted(watch.trace.band.median)
        switch watch.state {
        case .learning: return "I'm still learning what is normal here."
        case .steady: return "Nothing points to this."
        case .watch: return "This may be starting. I'm checking that it lasts."
        case .confirmed:
            switch spot {
            case .gearboxPressure: return "The pump now starts every \(now). It used to be \(usual)."
            case .clutchWear: return "The clutch now travels \(now) to grip. It used to be \(usual)."
            case .timingChain: return "The camshaft now sits \(now) behind. It used to be \(usual)."
            case .coolantLeak: return tankConclusion
            }
        }
    }

    private var tankConclusion: String {
        switch report.tank.state {
        case nil: return "No sensor shows a slow leak. Your eyes can."
        case .learning: return "One more look, and I can start comparing."
        case .steady: return "The level is holding."
        case .watch: return "The last reading was lower than before."
        case .confirmed: return "Two readings in a row are lower. Coolant is going somewhere."
        }
    }

    public var next: String {
        switch (spot, report.state(spot)) {
        case (_, .confirmed): return spot.whenConfirmed
        case (.coolantLeak, .watch): return "One reading can be off. Look again within a week, with the engine cold."
        case (.coolantLeak, _): return "Look once a month with the engine cold and the car on level ground. Never open the tank while it is hot."
        case (_, nil): return "I have to ask the car for this reading, and today I only listen. It waits for your adapter and your go-ahead."
        case (_, .watch): return "Nothing to do yet."
        default: return "I'll tell you when the first sign shows."
        }
    }

    /// Always a range, and always said to be about the made-up car.
    public var timeLeft: String? {
        guard report.synthetic, let left = report.watch(spot)?.tripsLeft else { return nil }
        guard let high = left.high else { return "At least \(left.low) more trips before this made-up car breaks down." }
        if left.low == 0 { return "This made-up car could break down any day now, and within about \(high) trips." }
        return "Between \(left.low) and \(high) more trips before this made-up car breaks down."
    }

    public var drill: String? {
        guard let score = report.score(spot) else { return nil }
        let caught = "I caught \(score.caught) of \(score.runs) simulated failures"
        let unit = spot == .coolantLeak ? "days before the level reached MIN" : "trips before the breakdown"
        return "\(caught), usually about \(Int(score.notice.rounded())) \(unit). In the worst tenth it was \(Int(score.noticePoor.rounded())) or fewer."
    }

    /// The hardest case: the part was already wearing when Maya first saw it.
    public var drillAlreadyWorn: String? {
        guard let score = report.drills.alreadyWorn[spot.rawValue] else { return nil }
        return "If it had already begun when I started, I caught \(score.caught) of \(score.runs)."
    }
}
