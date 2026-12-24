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
        points: medians.enumerated().map { .init(trip: $0 + 1, median: $1, samples: 30, evidence: $0 < 4 ? 0 : Double($0 - 3) * 0.6) },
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

        let first = try #require(model.sensors.first)
        let before = model.openFindings.count
        model.setAside(first, .known)
        #expect(model.openFindings.count == before - 1)
        #expect(model.visibleFindings.count == before, "setting aside hides, it does not delete")
        model.setAside(first, nil)
        #expect(model.openFindings.count == before)
        model.setAside(first, .known)
        await model.setDemoFindings(false)
        #expect(model.setAside.isEmpty)
    }
}
