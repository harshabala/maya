import Foundation
@testable import MayaKit
import Testing

private let repoRoot = CoreLocator.repoRoot()
private let daemon = CoreLocator.daemonBinary(environment: [:], repoRoot: repoRoot)

/// Eight trips: four to learn from, a rise from the fifth, noticed at six, confirmed at eight.
private func rising(_ regime: String = "cruise") -> SensorTrace {
    let medians = [1.0, 1.2, 0.9, 1.1, 2, 3, 4, 5]
    return SensorTrace(
        signal: "s", signalName: "Sig", unit: "%", regime: regime, finding: "F-001", baselineTrips: 4,
        band: .init(p5: 0.9, median: 1, p95: 1.2),
        points: medians.enumerated().map { .init(trip: $0 + 1, median: $1, samples: 30, evidence: $0 < 4 ? 0 : Double($0 - 3) * 0.6, trend: $1) },
        events: [
            .init(trip: 4, kind: .learned), .init(trip: 5, kind: .onset),
            .init(trip: 6, kind: .watch), .init(trip: 8, kind: .confirmed),
        ]
    )
}

private func thinking(_ trace: SensorTrace, _ trip: Int) -> SensorThinking {
    SensorThinking(sensor: Sensor(id: "s", name: "Sig", traces: [trace]), trace: trace, trip: trip, confirmTrips: 2)
}

@Test func verdictFollowsTheTripsMayaHasSeen() {
    let trace = rising()
    #expect([3, 4, 5, 6, 7, 8].map { trace.verdict(asOf: $0) } == [.learning, .steady, .steady, .watch, .watch, .confirmed])
}

@Test func lookingBackNeverTellsWhatCameLater() {
    let atFive = thinking(rising(), 5)
    let words = ([atFive.conclusion, atFive.nextStep] + atFive.steps.flatMap { [$0.says, $0.because] }).joined(separator: " ")
    for later in ["trip 6", "trip 8", "3%", "5%"] { #expect(!words.contains(later), "\(later) in: \(words)") }
    #expect(!atFive.steps.contains { $0.kind == .watched || $0.kind == .confirmed })
    #expect(thinking(rising(), 3).steps.map(\.kind) == [.listened, .normal])
    #expect(thinking(rising(), 7).nextStep.contains("1 more trip."))
}

@Test func aConfirmedDriftAdmitsWhatMayaCannotKnow() {
    let now = thinking(rising(), 8)
    #expect(now.steps.last?.kind == .limits)
    #expect(now.conclusion == "This has changed. It is usually 1% and is now 5%." || now.conclusion.contains("1.0%"))
    let note = now.workshopNote(sourceLabel: "Demo data: synthetic")
    #expect(note.contains("Cruise: usual"))
    #expect(note.hasSuffix("Source: Demo data: synthetic"))
}

@Test func longTimesReadAsMinutes() {
    var trace = rising("whole trip")
    trace.unit = "s"
    #expect(trace.formatted(535) == "8 min 55 s")
    trace.unit = nil
    #expect(trace.formatted(535).hasSuffix("(unit unknown)"))
}

@Test func theCrossCheckIsToldAsItStoodThatDay() {
    var trace = rising()
    trace.per100Trips = 100
    trace.cross = .init(
        partners: [.init(signal: "p", signalName: "Other sensor", because: "Both see it.")],
        readings: [.init(trip: 6, reading: .unclear), .init(trip: 8, reading: .alone)]
    )
    #expect(thinking(trace, 5).pointsTo == nil, "nothing to check before there is a drift")
    #expect(thinking(trace, 7).pointsTo == .unclear)
    let now = thinking(trace, 8)
    #expect(now.nextStep.contains("test the sensor"))
    #expect(now.steps.first { $0.kind == .partners }?.says.contains("points to the sensor, not the car") == true)
    #expect(now.steps.first { $0.kind == .trend }?.says.hasPrefix("Since trip 5 it has risen") == true)
    #expect(!thinking(trace, 7).steps.contains { $0.kind == .trend }, "the rate covers the whole drift")
    trace.cross?.readings[1].reading = .together
    #expect(!thinking(trace, 8).nextStep.contains("test the sensor"))
}

@Test func everyCarSensorHasOnePlaceInTheModelAndARouteToMaya() throws {
    struct Layout: Decodable {
        struct Wire: Decodable { var from: String; var to: String; var path: [[Double]] }
        var sensors: [String: [Double]]
        var units: [String: [Double]]
        var wires: [String: Wire]
    }
    let file = repoRoot.appendingPathComponent("apps/macos/Sources/Maya/Car/Model/octavia.json")
    let layout = try JSONDecoder().decode(Layout.self, from: Data(contentsOf: file))
    #expect(Set(CarSensor.all.map(\.code)) == Set(layout.sensors.keys))
    #expect(CarSensor.all.count == Set(CarSensor.all.map(\.code)).count)
    for sensor in CarSensor.all {
        let wire = try #require(layout.wires[sensor.code])
        #expect(wire.to == sensor.controller.code, "\(sensor.code) is drawn to the controller it is said to reach")
        #expect(sensor.path.last?.id == "obd")
        #expect(sensor.controller == .gateway || layout.wires[sensor.controller.code]?.to == "J533")
    }
}

@Suite(.enabled(if: daemon != nil, "build maya-daemon first"))
struct InsightsCoreTests {
    @Test @MainActor func demoShowsEveryOutcomeAndSettingAsideIsReversible() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("maya-in-\(UUID().uuidString)")
        let client = CoreClient()
        try client.startDaemon(
            binary: try #require(daemon),
            extraEnvironment: ["MAYA_ROOT": repoRoot.path, "MAYA_DATA_DIR": dir.path], storage: .memory
        )
        defer { client.shutdown(); try? FileManager.default.removeItem(at: dir) }
        let model = AppModel(core: client)
        #expect(model.sensors.isEmpty)
        await model.setDemoFindings(true)
        #expect(Set(model.sensors.map(\.latest)) == [.confirmed, .watch, .steady])
        #expect(model.sensors.contains { $0.traces.contains { $0.events.contains { $0.kind == .dropped } } })
        #expect(model.sensors.first?.latest == .confirmed, "what needs attention comes first")

        // Each step list can be keyed by its ids, at every trip of every trace.
        for sensor in model.sensors {
            for trace in sensor.traces {
                for point in trace.points {
                    let ids = SensorThinking(sensor: sensor, trace: trace, trip: point.trip, confirmTrips: 4).steps.map(\.id)
                    #expect(Set(ids).count == ids.count)
                }
            }
        }

        // Every watched signal can be found on the car.
        for sensor in model.sensors { #expect(!CarSensor.behind(sensor.id).isEmpty, "\(sensor.id)") }
        #expect(try model.verdict(#require(CarSensor.named("G62"))) == .confirmed)

        let first = try #require(model.sensors.first { $0.id == "coolant_temperature" })
        defer { model.setAside(first, nil) }
        let before = model.openFindings.count
        model.setAside(first, .known)
        #expect(model.openFindings.count == before - 1)
        #expect(model.visibleFindings.count == before, "setting aside hides, it does not delete")
        model.setAside(first, nil)
        #expect(model.openFindings.count == before)
        model.setAside(first, .known)
        await model.setDemoFindings(false)
        // It is remembered, by this app and by the next launch.
        let next = AppModel(core: client)
        await next.setDemoFindings(true)
        #expect(next.setAsideReason(first) == .known)
        #expect(next.openFindings.count == before - 1)
        next.setAside(first, nil)
    }
}
