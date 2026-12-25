import Foundation
@testable import MayaKit
import Testing

private let repoRoot = CoreLocator.repoRoot()
private let daemon = CoreLocator.daemonBinary(environment: [:], repoRoot: repoRoot)

@Suite(.enabled(if: daemon != nil, "build maya-daemon first"))
struct WeakSpotTests {
    private func withCore(_ body: (CoreClient) async throws -> Void) async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("maya-weak-\(UUID().uuidString)")
        let client = CoreClient()
        try client.startDaemon(
            binary: try #require(daemon),
            extraEnvironment: ["MAYA_ROOT": repoRoot.path, "MAYA_DATA_DIR": dir.path], storage: .memory
        )
        defer { client.shutdown(); try? FileManager.default.removeItem(at: dir) }
        try await body(client)
    }

    @Test func theDemoIsMarkedSyntheticAndItsTimeLeftIsAboutAMadeUpCar() async throws {
        try await withCore { client in
            let report = try client.failures(demo: true, tank: [])
            #expect(report.synthetic)
            let story = WeakSpotStory(spot: .gearboxPressure, report: report)
            #expect(report.state(.gearboxPressure) == .confirmed)
            #expect(try #require(story.timeLeft).contains("made-up car"))
            for spot in WeakSpot.allCases {
                let story = WeakSpotStory(spot: spot, report: report)
                #expect(story.drill != nil)
                #expect((story.drillAlreadyWorn != nil) == (spot != .coolantLeak))
            }
        }
    }

    @Test func withoutDemoDataOnlyTheTankIsJudged() async throws {
        try await withCore { client in
            let day = { (n: Double) in Date(timeIntervalSince1970: 1_790_000_000 + n * 86_400) }
            let empty = try client.failures(demo: false, tank: [])
            #expect(WeakSpot.allCases.allSatisfy { empty.state($0) == nil })
            let checks = [70.0, 71, 50, 48].enumerated().map {
                TankCheck(date: day(Double($0.offset) * 30), level: $0.element, toppedUp: false)
            }
            let report = try client.failures(demo: false, tank: checks)
            #expect(!report.synthetic)
            #expect(report.state(.coolantLeak) == .confirmed)
            #expect(report.state(.gearboxPressure) == nil)
            #expect(WeakSpotStory(spot: .gearboxPressure, report: report).timeLeft == nil)
            #expect(report.tank.checks.map(\.day) == [0, 30, 60, 90])
        }
    }

    @Test func everyWeakSpotPointsAtARealPartOfTheCarModel() {
        for code in WeakSpot.allCases.compactMap(\.sensorCode) { #expect(CarSensor.named(code) != nil) }
    }
}
