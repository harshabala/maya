import Foundation
@testable import MayaKit
import Testing

/// These tests start the real `maya-daemon --stdio --memory` built by cargo
/// (`cargo build -p maya-daemon` in core/). They never touch an adapter: only the
/// simulator and committed fixtures are used, with a throwaway data dir.
private let repoRoot = CoreLocator.repoRoot()
private let daemon = CoreLocator.daemonBinary(environment: [:], repoRoot: repoRoot)

private func startedClient() throws -> (CoreClient, URL) {
    let dataDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("maya-swift-tests-\(UUID().uuidString)")
    let client = CoreClient()
    try client.startDaemon(
        binary: try #require(daemon),
        extraEnvironment: ["MAYA_ROOT": repoRoot.path, "MAYA_DATA_DIR": dataDir.path],
        storage: .memory
    )
    return (client, dataDir)
}

@Test func repoRootPointsAtCheckout() {
    #expect(FileManager.default.fileExists(atPath: repoRoot.appendingPathComponent("SAFETY.md").path))
}

@Test func testFormatHexPayload() {
    #expect(formatHexPayload("") == "")
    #expect(formatHexPayload("00") == "00")
    #expect(formatHexPayload("0102") == "0102")
    #expect(formatHexPayload("010203") == "0102 03")
    #expect(formatHexPayload("0100000000000000") == "0100 0000 0000 0000")
    #expect(formatHexPayload("deadbeef") == "DEAD BEEF")
    #expect(formatHexPayload("de ad be ef") == "DEAD BEEF")
}

@Suite(.enabled(if: daemon != nil, "build maya-daemon first: cd core && cargo build -p maya-daemon"))
struct CoreClientTests {
    @Test func helloReportsObserverOnly() throws {
        let (client, dir) = try startedClient()
        defer { client.shutdown(); try? FileManager.default.removeItem(at: dir) }
        let hello = try client.hello()
        #expect(hello.product == "Maya")
        #expect(hello.writeCapable == false)
        #expect(hello.protocolVersion == "1")
    }

    @Test func replayFixtureMatchesExpectedSummary() throws {
        let (client, dir) = try startedClient()
        defer { client.shutdown(); try? FileManager.default.removeItem(at: dir) }

        let fixtures = try client.listFixtures()
        let idle = try #require(fixtures.first { $0.hasSuffix("mqb-idle.jsonl") })

        let status = try client.replayLoad(path: idle)
        #expect(status.frameCount == 12)
        #expect(status.transmitting == false)
        #expect(status.listenOnly)
        #expect(status.logSha256?.count == 64)

        let frames = try client.frames(limit: 100)
        #expect(frames.count == 12)
        #expect(frames.allSatisfy { $0.direction == "rx" })

        let expectedURL = repoRoot.appendingPathComponent("fixtures/expected/mqb-idle.summary.json")
        let expected = try JSONSerialization.jsonObject(with: Data(contentsOf: expectedURL)) as? [String: Any]
        let ids = try #require(expected?["arbitration_ids_hex"] as? [String])
        #expect(Set(frames.map(\.arbitrationId)) == Set(ids))

        let sessions = try client.sessions()
        #expect(sessions.count == 1)
        #expect(sessions.first?.transmitting == false)
        #expect(sessions.first?.bitrate == 500_000)
    }

    @Test func vehicleProfileDecodesTheSeededRecord() throws {
        let (client, dir) = try startedClient()
        defer { client.shutdown(); try? FileManager.default.removeItem(at: dir) }
        let profile = try client.vehicleProfile()
        #expect(profile.nickname == "Maya")
        #expect(profile.make == "Skoda")
        #expect(profile.model == "Octavia")
        #expect(profile.platform == "MQB")
        #expect(profile.profileKind == "maya")
        #expect(profile.engine?.isEmpty == false)
        #expect(profile.transmission?.isEmpty == false)
    }

    @Test func listingScenariosDoesNotStartASession() async throws {
        let (client, dir) = try startedClient()
        defer { client.shutdown(); try? FileManager.default.removeItem(at: dir) }
        let model = await AppModel(core: client)
        await model.refreshDiagScenarios()
        let report = await model.diagReport
        let runs = await model.diagRunCount
        let scenarios = await model.diagScenarios
        #expect(report == nil)
        #expect(runs == 0)
        #expect(scenarios.count == 8)
    }

    @Test func diagnosticsLabRunsOnlyAgainstTheSimulator() throws {
        let (client, dir) = try startedClient()
        defer { client.shutdown(); try? FileManager.default.removeItem(at: dir) }
        let list = try client.diagScenarios()
        #expect(list.stage == "simulated")
        #expect(list.scenarios.count == 8)
        let normal = try client.diagSimulate("normal")
        #expect(normal.simulated)
        #expect(normal.chainValid)
        #expect(normal.matchedCount == normal.steps.count)
        #expect(asciiPreview(hex: normal.steps[0].dataHex) == "5Q0907530SIM")
        let asam = try #require(normal.operation("gateway.asam_dataset"))
        #expect(!asam.clearsStage3, "community evidence would not run on a real car yet")
        let pending = try client.diagSimulate("endless_pending")
        #expect(pending.halted != nil)
        #expect(pending.steps.map(\.status) == ["failed", "refused"])
    }

    @Test func dryRunHoldsBackEverythingWhenAnotherTesterIsOnTheBus() throws {
        let (client, dir) = try startedClient()
        defer { client.shutdown(); try? FileManager.default.removeItem(at: dir) }
        let fixtures = try client.listFixtures()
        let tester = try #require(fixtures.first { $0.hasSuffix("mqb-with-tester.jsonl") })
        _ = try client.replayLoad(path: tester)
        let report = try client.diagDryRun()
        #expect(!report.sent)
        #expect(!report.bitrateConfirmed)
        #expect(report.diagnosticIdsSeen == ["0x710", "0x77A"])
        #expect(report.readyCount == 0)
        let part = try #require(report.operations.first { $0.id == "gateway.part_number" })
        #expect(part.framesHex == ["0322F187AAAAAAAA"])
        #expect(part.checks.first { $0.name == "Request ID free" }?.passed == false)
    }

    @Test func moduleMapIsExpectedFromProfileUntilConfirmed() throws {
        let (client, dir) = try startedClient()
        defer { client.shutdown(); try? FileManager.default.removeItem(at: dir) }
        let map = try client.moduleMap()
        #expect(map.authoritative == false)
        #expect(map.modules.contains { $0.logicalAddress == "19" && $0.role == "CAN Gateway" })
        #expect(map.modules.allSatisfy { !$0.logicalAddress.isEmpty && !$0.role.isEmpty })
    }

    @Test func forbiddenMethodIsRejected() throws {
        let (client, dir) = try startedClient()
        defer { client.shutdown(); try? FileManager.default.removeItem(at: dir) }
        #expect(throws: CoreError.self) {
            let _: [String: String] = try client.call("adapter.send", params: ["data": "00"])
        }
        // The connection survives a rejected call.
        #expect(try client.hello().writeCapable == false)
    }

    @Test func callAfterStopThrows() throws {
        let (client, dir) = try startedClient()
        defer { try? FileManager.default.removeItem(at: dir) }
        client.shutdown()
        #expect(client.state == .disconnected)
        #expect(throws: CoreError.self) { try client.hello() }
    }

    @MainActor
    @Test func modelLoadsFixtureEndToEnd() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("maya-swift-tests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = AppModel()
        await model.connect(
            binary: try #require(daemon),
            repoRoot: repoRoot,
            storage: .memory,
            extraEnvironment: ["MAYA_DATA_DIR": dir.path]
        )
        defer { model.disconnect() }
        #expect(model.isConnected)
        #expect(model.writeCapable == false)
        let idle = try #require(model.fixtures.first { $0.hasSuffix("mqb-idle.jsonl") })

        await model.loadFixture(idle)
        #expect(model.lastError == nil)
        #expect(model.frames.count == 12)
        #expect(Set(model.frames.map(\.id)).count == 12)
        #expect(model.connection == .replay)
        #expect(model.transmitting == false)
        #expect(model.sessions.count == 1)
    }

    @MainActor
    @Test func modelReportsMissingFixture() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("maya-swift-tests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let model = AppModel()
        await model.connect(
            binary: try #require(daemon),
            repoRoot: repoRoot,
            storage: .memory,
            extraEnvironment: ["MAYA_DATA_DIR": dir.path]
        )
        defer { model.disconnect() }
        await model.loadFixture(dir.appendingPathComponent("nope.jsonl").path)
        #expect(model.lastError != nil)
        #expect(model.frames.isEmpty)
        #expect(model.isConnected)
    }
}
