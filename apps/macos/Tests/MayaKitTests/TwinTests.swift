import Foundation
@testable import MayaKit
import Testing

private let repoRoot = CoreLocator.repoRoot()
private let daemon = CoreLocator.daemonBinary(environment: [:], repoRoot: repoRoot)

@Test func unknownIsNeverAKnownValue() {
    #expect(TwinController.known("unknown") == nil)
    #expect(TwinController.known("5Q0") == "5Q0")
    #expect(PlanOutcome.noMatchText == "Maya has no operation for that yet.")
    #expect(TwinLabels.rehearsed == "Rehearsed on the twin. Nothing was sent to the car.")
}

@Suite(.enabled(if: daemon != nil, "build maya-daemon first"))
struct TwinCoreTests {
    private func started() throws -> (CoreClient, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("maya-twin-\(UUID().uuidString)")
        let client = CoreClient()
        try client.startDaemon(
            binary: try #require(daemon),
            extraEnvironment: ["MAYA_ROOT": repoRoot.path, "MAYA_DATA_DIR": dir.path], storage: .memory)
        return (client, dir)
    }

    @Test @MainActor func theTwinIsALabelledPlaceholderWithUnknownFieldsForRealControllers() async throws {
        let (client, dir) = try started()
        defer { client.shutdown(); try? FileManager.default.removeItem(at: dir) }
        let model = AppModel(core: client)
        await model.refreshTwin()
        let state = try #require(model.twinState)
        #expect(state.twin.label == TwinLabels.placeholder)
        #expect(state.twin.placeholder && !state.twin.readFromCar)
        for c in state.twin.controllers where !c.synthetic {
            #expect(TwinController.known(c.partNumber) == nil)
            #expect(TwinController.known(c.coding) == nil)
            #expect(c.adaptations == nil)
        }
        let synth = try #require(state.twin.controllers.first { $0.synthetic })
        #expect(synth.role.contains("SYNTHETIC"))
    }

    @Test @MainActor func aMatchedRequestIsRehearsedAndRolledBack() async throws {
        let (client, dir) = try started()
        defer { client.shutdown(); try? FileManager.default.removeItem(at: dir) }
        let model = AppModel(core: client)
        await model.rehearse("Make the indicator blink five times instead of three")
        let plan = try #require(model.planOutcome?.plan)
        #expect(model.planOutcome?.isPlan == true)
        #expect(plan.value(plan.current) == "3 blinks" && plan.value(plan.proposed) == "5 blinks")
        #expect(plan.synthetic && plan.matchedPrediction)
        #expect(plan.banner == TwinLabels.rehearsed)
        #expect(!plan.realCarFramesAllowed)
        #expect(plan.realCarRefusal.hasPrefix("Refused"))
        #expect(model.twinState?.canRollBack == true)
        await model.rollbackTwin()
        #expect(model.planOutcome == nil)
        #expect(model.twinState?.canRollBack == false)
        #expect(model.twinState?.twin.revision == 0)
    }

    @Test @MainActor func aRequestWithNoMatchHasNoPlan() async throws {
        let (client, dir) = try started()
        defer { client.shutdown(); try? FileManager.default.removeItem(at: dir) }
        let model = AppModel(core: client)
        await model.rehearse("disable the traction control")
        #expect(model.planOutcome?.kind == "no_match")
        #expect(model.planOutcome?.plan == nil)
        #expect(model.planOutcome?.message == PlanOutcome.noMatchText)
        #expect(model.twinState?.twin.revision == 0)
    }
}
