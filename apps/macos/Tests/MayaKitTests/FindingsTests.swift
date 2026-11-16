import Foundation
@testable import MayaKit
import Testing

private let repoRoot = CoreLocator.repoRoot()
private let daemon = CoreLocator.daemonBinary(environment: [:], repoRoot: repoRoot)

private func report(synthetic: Bool) -> InsightReport {
    let band = InsightBand(p5: 1, median: 2, p95: 3, sigma: 0.5)
    let ev = InsightEvidence(trip: 31, regime: "warm idle", tStartS: 0, tEndS: 10, samples: 20, median: 4)
    let a = InsightAnomaly(signal: "s", signalName: "S", regime: "warm idle", direction: "up", level: .confirmed,
                           band: band, recentMedian: 4, onsetTrip: 30, alarmTrip: 34, evidence: [ev])
    let f = InsightFinding(id: "F-001", level: .confirmed, sentence: "x.", rule: "r", firstTrip: 30, alarmTrip: 34,
                           confirmTrips: 4, anomalies: [a])
    return InsightReport(synthetic: synthetic, sourceLabel: "l", tripsAnalysed: 60, droppedWatches: 0, findings: [f])
}

@Test func findingsAreHiddenUnlessDemoIsOnAndTheReportIsSynthetic() {
    #expect(FindingsPresentation.visible(report: report(synthetic: true), demoEnabled: false).isEmpty)
    #expect(FindingsPresentation.visible(report: nil, demoEnabled: true).isEmpty)
    // A report that is not synthetic has no source the app can vouch for yet.
    #expect(FindingsPresentation.visible(report: report(synthetic: false), demoEnabled: true).isEmpty)
    #expect(FindingsPresentation.visible(report: report(synthetic: true), demoEnabled: true).count == 1)
    #expect(FindingsPresentation.emptyReason == "No findings yet: Maya has no decoded signals from the car.")
}

@Suite(.enabled(if: daemon != nil, "build maya-daemon first"))
struct FindingsCoreTests {
    @Test @MainActor func demoFindingsComeFromTheCoreAndAreMarkedSynthetic() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("maya-find-\(UUID().uuidString)")
        let client = CoreClient()
        try client.startDaemon(
            binary: try #require(daemon),
            extraEnvironment: ["MAYA_ROOT": repoRoot.path, "MAYA_DATA_DIR": dir.path],
            storage: .memory
        )
        defer { client.shutdown(); try? FileManager.default.removeItem(at: dir) }
        let model = AppModel(core: client)
        #expect(model.visibleFindings.isEmpty)
        await model.setDemoFindings(true)
        let report = try #require(model.insightReport)
        #expect(report.synthetic)
        #expect(report.sourceLabel.hasPrefix("Demo data"))
        #expect(!model.visibleFindings.isEmpty)
        for f in model.visibleFindings {
            #expect(!f.anomalies.isEmpty && f.anomalies.allSatisfy { !$0.evidence.isEmpty })
        }
        await model.setDemoFindings(false)
        #expect(model.visibleFindings.isEmpty)
    }
}
