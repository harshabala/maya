import Foundation

/// One step in how Maya reached a verdict, in its own words.
public struct ThoughtStep: Equatable, Identifiable, Sendable {
    public enum Kind: String, Sendable {
        case listened, normal, compared, weighed, watched, dropped, confirmed, trend, crossChecked, partners, limits
    }

    public var kind: Kind
    /// The step's trip when it is tied to one, so a sensor can be watched twice.
    public var trip: Int?
    public var says: String
    /// The assumption or rule behind it, shown smaller.
    public var because: String
    public var id: String { "\(kind.rawValue)-\(trip ?? 0)" }

    public var icon: IconName {
        switch kind {
        case .listened: return .waveform
        case .normal: return .ruler
        case .compared: return .arrowsSplit
        case .weighed: return .scales
        case .watched: return .eye
        case .dropped: return .xCircle
        case .confirmed: return .warning
        case .trend: return .chartLineUp
        case .crossChecked: return .magnifyingGlass
        case .partners: return .circuitry
        case .limits: return .question
        }
    }
}

/// Turns the core's trace into the steps a person can follow. Every number comes from the
/// trace and every rule named here is one the core applies. No model writes any of it.
public struct SensorThinking: Sendable {
    public var sensor: Sensor
    public var trace: SensorTrace
    /// Everything is told as Maya knew it once this trip was over.
    public var trip: Int
    public var confirmTrips: Int

    public init(sensor: Sensor, trace: SensorTrace, trip: Int, confirmTrips: Int) {
        self.sensor = sensor
        self.trace = trace
        self.trip = trip
        self.confirmTrips = confirmTrips
    }

    public var verdict: SensorVerdict { trace.verdict(asOf: trip) }
    private var seen: [SensorTrace.Point] { trace.points.filter { $0.trip <= trip } }
    private var now: SensorTrace.Point? { seen.last }
    private var range: String { "\(trace.formatted(trace.band.p5)) to \(trace.formatted(trace.band.p95))" }
    private var condition: String { trace.isWholeTrip ? "over the whole trip" : "at \(trace.regime)" }

    /// The answer, first. The steps are for anyone who wants to check it.
    public var conclusion: String {
        guard let now else { return "I have no trips for this yet." }
        let usual = trace.formatted(trace.band.median)
        let value = trace.formatted(now.median)
        switch verdict {
        case .learning:
            return "I'm still learning what is normal here."
        case .steady:
            return trace.band.contains(now.median)
                ? "This is steady. It is \(value), inside its usual range."
                : "This is \(value) on this trip, outside its usual range, but there isn't enough to call it a change."
        case .watch:
            return "This may be changing. It is usually \(usual) and is now \(value). I'm not sure yet."
        case .confirmed:
            return trace.band.contains(now.median)
                ? "This drifted, but it is \(value) on this trip, back inside its usual range."
                : "This has changed. It is usually \(usual) and is now \(value)."
        }
    }

    /// What the owner can do about it, and nothing Maya has no basis for.
    public var nextStep: String {
        switch verdict {
        case .learning, .steady: return "There is nothing for you to do."
        case .watch:
            let left = max(0, confirmTrips - held)
            return "There is nothing to do yet. I'll know after \(count(left, "more trip"))."
        case .confirmed:
            return pointsTo == .alone
                ? "Ask a workshop to test the sensor before anything else. The note below has the numbers."
                : "It is worth showing to a workshop. The note below has the numbers they will ask for."
        }
    }

    /// Where the cross-check points, once there is a drift worth pointing at.
    public var pointsTo: SensorTrace.CrossCheck.Reading? {
        verdict >= .watch ? trace.crossReading(asOf: trip) : nil
    }

    /// Trips since the open watch was raised.
    private var held: Int {
        guard let raised = trace.events.last(where: { $0.kind == .watch && $0.trip <= trip }) else { return 0 }
        return seen.filter { $0.trip > raised.trip }.count
    }

    public var steps: [ThoughtStep] {
        guard let now else { return [] }
        var steps = [ThoughtStep(
            kind: .listened,
            says: trace.isWholeTrip
                ? "I took one number from each of \(count(seen.count, "trip"))."
                : "I listened to \(count(seen.count, "trip")) \(condition).",
            because: trace.isWholeTrip
                ? "This is measured once per trip, so each trip counts once."
                : "I only compare like with like: an engine \(condition) is judged against itself \(condition)."
        )]
        guard verdict != .learning else {
            steps.append(ThoughtStep(
                kind: .normal,
                says: "I don't know what is normal yet. \(seen.count) of the \(trace.baselineTrips) trips I learn from are in.",
                because: "I don't judge anything until I have them."
            ))
            return steps
        }
        steps.append(ThoughtStep(
            kind: .normal,
            says: "Normal for this car is \(range).",
            because: "I learned that from its first \(trace.baselineTrips) trips, not from a factory limit. If it was already wrong then, I would not know."
        ))
        let inside = trace.band.contains(now.median)
        steps.append(ThoughtStep(
            kind: .compared,
            says: "Trip \(now.trip) was \(trace.formatted(now.median)), \(inside ? "inside" : (now.median > trace.band.p95 ? "above" : "below")) that range.",
            because: trace.isWholeTrip
                ? "That is the one measurement I have from the trip."
                : "That is the middle value of \(count(now.samples, "sample")) from the trip."
        ))
        steps.append(weighed(now))
        steps += history
        if let trend { steps.append(trend) }
        if let cross = crossCheck { steps.append(cross) }
        if let partners { steps.append(partners) }
        if verdict >= .watch {
            steps.append(ThoughtStep(
                kind: .limits,
                says: "I can't tell you the cause, or how urgent it is.",
                because: "I can only see that the number moved. A fault code or a workshop check is what would tell you why."
            ))
        }
        return steps
    }

    private func weighed(_ now: SensorTrace.Point) -> ThoughtStep {
        let share = min(now.evidence, 1).formatted(.percent.precision(.fractionLength(0)))
        let says: String
        if now.evidence > 1 {
            says = "Trip after trip, that adds up to enough evidence to speak up."
        } else if now.evidence < 0.005 {
            says = "Nothing is adding up from trip to trip."
        } else {
            says = "Trip after trip, that adds up to \(share) of the evidence I need."
        }
        return ThoughtStep(
            kind: .weighed, says: says,
            because: "Two separate checks have to agree, and one odd trip can only count for so much, so a single spike never raises an alarm."
        )
    }

    /// The watches raised so far and how each one ended, in order.
    private var history: [ThoughtStep] {
        trace.events.enumerated().compactMap { index, event in
            guard event.trip <= trip else { return nil }
            switch event.kind {
            case .learned, .onset:
                return nil
            case .watch:
                // The core dates the start of a drift only when it raises the watch.
                let onset = index > 0 && trace.events[index - 1].kind == .onset ? trace.events[index - 1].trip : event.trip
                return ThoughtStep(
                    kind: .watched, trip: event.trip,
                    says: "At trip \(event.trip) I began to check it. Looking back, it started around trip \(onset).",
                    because: "It has to hold for \(count(confirmTrips, "more trip")) before I call it real."
                )
            case .confirmed:
                return ThoughtStep(
                    kind: .confirmed, trip: event.trip,
                    says: "By trip \(event.trip) it had held, so I call it real.",
                    because: "It was still past both checks \(count(confirmTrips, "trip")) after I first noticed."
                )
            case .dropped:
                return ThoughtStep(
                    kind: .dropped, trip: event.trip,
                    says: "By trip \(event.trip) it had not held, so I dropped it.",
                    because: "It was no longer past both checks, so I set the evidence back to nothing and carried on."
                )
            }
        }
    }

    /// The rate is worked out over the whole drift, so it is told only from the newest trip.
    private var trend: ThoughtStep? {
        guard let rate = trace.per100Trips, trip == trace.lastTrip, verdict == .confirmed,
              let onset = trace.events.last(where: { $0.kind == .onset })?.trip
        else { return nil }
        return ThoughtStep(
            kind: .trend,
            says: "Since trip \(onset) it has \(rate > 0 ? "risen" : "fallen") by about \(trace.formatted(abs(rate))) every 100 trips.",
            because: "I take the middle of the slopes between every pair of trips, so one odd trip can't bend it."
        )
    }

    /// Whether a second sensor that sees the same thing agrees.
    private var partners: ThoughtStep? {
        guard let pointsTo, let partner = trace.cross?.partners.first else { return nil }
        let why = partner.because.map { $0 + " " } ?? ""
        let other = "\(partner.signalName.prefix(1).lowercased())\(partner.signalName.dropFirst())"
        switch pointsTo {
        case .alone:
            return ThoughtStep(
                kind: .partners,
                says: "The \(other) has not moved, so this points to the sensor, not the car.",
                because: why + "If the car had changed, I would expect to see it in both."
            )
        case .together:
            return ThoughtStep(
                kind: .partners,
                says: "The \(other) moved as well, so this points to the car, not the sensor.",
                because: why + "Two sensors rarely go wrong together."
            )
        case .unclear:
            return ThoughtStep(
                kind: .partners,
                says: "I'm comparing it with the \(other). It is too early to tell a tired sensor from a change in the car.",
                because: why + "One of the two has not moved far enough to be sure."
            )
        }
    }

    private var crossCheck: ThoughtStep? {
        let others = sensor.traces
        guard verdict >= .watch, others.count > 1 else { return nil }
        let seeing = others.filter { $0.verdict(asOf: trip) >= .watch }.count
        return ThoughtStep(
            kind: .crossChecked,
            says: seeing == others.count
                ? "I see it in all \(others.count) driving conditions I watch."
                : "I see it in \(seeing) of the \(others.count) driving conditions I watch.",
            because: seeing > 1
                ? "The same change in more than one condition is less likely to be down to one kind of driving."
                : "A change in only one condition may be down to how the car was driven."
        )
    }

    /// Plain text to hand to a workshop. It says where the numbers came from.
    public func workshopNote(sourceLabel: String) -> String {
        let latest = SensorThinking(sensor: sensor, trace: trace, trip: trace.lastTrip, confirmTrips: confirmTrips)
        var lines = [sensor.name, latest.conclusion]
        lines += latest.steps.filter { $0.kind == .trend || $0.kind == .partners }.map(\.says)
        lines.append("")
        for t in sensor.traces {
            guard let first = t.points.first, let last = t.points.last else { continue }
            let where_ = t.isWholeTrip ? "Whole trip" : t.regime.prefix(1).uppercased() + t.regime.dropFirst()
            lines.append("\(where_): usual \(t.formatted(t.band.p5)) to \(t.formatted(t.band.p95)), now \(t.formatted(last.median)). \(t.verdict(asOf: t.lastTrip).label). Trips \(first.trip) to \(last.trip).")
        }
        lines += ["", "Source: \(sourceLabel)"]
        return lines.joined(separator: "\n")
    }

    private func count(_ n: Int, _ noun: String) -> String {
        "\(n.formatted()) \(noun)\(n == 1 ? "" : "s")"
    }
}
