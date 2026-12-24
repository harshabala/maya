import Foundation
@testable import MayaKit
import Testing

private let repoRoot = CoreLocator.repoRoot()
private let daemon = CoreLocator.daemonBinary(environment: [:], repoRoot: repoRoot)

private func report(synthetic: Bool) -> InsightReport {
    let band = InsightBand(p5: 1, median: 2, p95: 3, sigma: 0.5)
    let ev = InsightEvidence(trip: 31, regime: "warm idle", tStartS: 0, tEndS: 10, samples: 20, median: 4)
    let a = InsightAnomaly(signal: "s", signalName: "S", unit: "%", unitKnown: true, regime: "warm idle", direction: "up", level: .confirmed,
                           band: band, recentMedian: 4, latestMedian: 4, onsetTrip: 30, alarmTrip: 34, evidence: [ev])
    let f = InsightFinding(id: "F-001", level: .confirmed, sentence: "x.", rule: "r", firstTrip: 30, alarmTrip: 34,
                           confirmTrips: 4, anomalies: [a])
    return InsightReport(synthetic: synthetic, sourceLabel: "l", tripsAnalysed: 60, droppedWatches: 0, confirmTrips: 4, traces: [], findings: [f])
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

@Test func formattedValuesCarryTheirUnitOrSayItIsUnknown() {
    let band = InsightBand(p5: 1.1, median: 1.5, p95: 1.9, sigma: 0.2)
    func anomaly(_ unit: String?, _ known: Bool) -> InsightAnomaly {
        InsightAnomaly(signal: "s", signalName: "Sig", unit: unit, unitKnown: known, regime: "cruise", direction: "up",
                       level: .watch, band: band, recentMedian: 2.9, latestMedian: 2.9, onsetTrip: 1, alarmTrip: 2,
                       evidence: [InsightEvidence(trip: 3, regime: "cruise", tStartS: 0, tEndS: 9, samples: 20, median: 2.4)])
    }
    let pct = anomaly("%", true)
    #expect(pct.bandText.contains("1%") || pct.bandText.contains("1.1%"))
    #expect(pct.formatted(2.9) == "2.9%")
    #expect(anomaly("rpm", true).formatted(1050) == "1,050 rpm")
    let unknown = anomaly(nil, false)
    #expect(unknown.formatted(2.9) == "2.9 (unit unknown)")
    #expect(unknown.evidenceText(unknown.evidence[0]).contains("(unit unknown)"))
}

@Suite(.enabled(if: daemon != nil, "build maya-daemon first"))
struct FindingsUnitTests {
    @Test @MainActor func noRenderedDemoFindingHoldsABareNumber() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("maya-fu-\(UUID().uuidString)")
        let client = CoreClient()
        try client.startDaemon(binary: try #require(daemon),
            extraEnvironment: ["MAYA_ROOT": repoRoot.path, "MAYA_DATA_DIR": dir.path], storage: .memory)
        defer { client.shutdown(); try? FileManager.default.removeItem(at: dir) }
        let report = try client.insightDemo()
        #expect(!report.findings.isEmpty)
        // A number must be followed by a unit: %, a space and a unit word, or "(unit unknown)".
        let suffixes = ["%", " rpm", " min", " s", " \u{b0}C", " km/h", " kPa", " (unit unknown)", " seconds", " samples"]
        for f in report.findings {
            var lines = [f.sentence]
            for a in f.anomalies {
                lines.append(a.bandText)
                lines += a.evidence.map { a.evidenceText($0) }
            }
            for line in lines {
                for m in line.matches(of: try Regex(#"\d[\d,]*(\.\d+)?"#)) {
                    let before = line[..<m.range.lowerBound]
                    if before.hasSuffix("Trip ") { continue } // an identifier, not a measurement
                    let after = line[m.range.upperBound...]
                    #expect(suffixes.contains { after.hasPrefix($0) }, "bare number \(line[m.range]) in: \(line)")
                }
            }
        }
    }
}
