import Foundation

/// One scripted Stage 1 session the core can run against its simulator (ADR-015).
public struct DiagScenario: Decodable, Equatable, Identifiable, Sendable {
    public var key: String
    public var title: String
    public var id: String { key }
}

public struct DiagScenarioList: Decodable, Equatable, Sendable {
    public var scenarios: [DiagScenario]
    public var stage: String
}

/// `diag.simulate`: what happened in one simulated session, from the core's own log.
public struct DiagReport: Decodable, Equatable, Sendable {
    public struct Operation: Decodable, Equatable, Identifiable, Sendable {
        public var id: String
        public var description: String
        public var ecu: String
        public var requestId: String
        public var responseId: String
        public var requestHex: String
        public var tier: String
        public var evidence: String
        public var confidence: Double
        public var stage3Threshold: Double

        /// Whether this request would be allowed on a real car at Stage 3 today.
        public var clearsStage3: Bool { confidence >= stage3Threshold }
    }

    public struct Step: Decodable, Equatable, Identifiable, Sendable {
        public var operation: String
        public var status: String
        public var detail: String
        public var dataHex: String
        public var confidence: Double
        public var id: String { operation + status + detail }
    }

    public struct LogEntry: Decodable, Equatable, Identifiable, Sendable {
        public var seq: Int
        public var atMs: Int
        public var kind: String
        public var canId: String?
        public var bytesHex: String
        public var note: String
        public var hash: String
        public var id: Int { seq }
    }

    public var scenario: String
    public var title: String
    public var simulated: Bool
    public var operations: [Operation]
    public var steps: [Step]
    public var log: [LogEntry]
    public var chainValid: Bool
    public var framesSent: Int
    public var halted: String?

    public func operation(_ id: String) -> Operation? {
        operations.first { $0.id == id }
    }

    public var matchedCount: Int { steps.filter { $0.status == "matched" }.count }
    public var stoppedCount: Int { steps.count - matchedCount }
}

extension CoreClient {
    public func diagScenarios() throws -> DiagScenarioList {
        try call("diag.scenarios")
    }

    public func diagSimulate(_ scenario: String) throws -> DiagReport {
        try call("diag.simulate", params: ["scenario": scenario])
    }
}

/// Printable ASCII for a hex payload, dots elsewhere, so identity strings read naturally.
public func asciiPreview(hex: String) -> String {
    let bytes = CanIdAggregator.bytes(fromHex: hex)
    return String(bytes.map { (0x20...0x7E).contains($0) ? Character(UnicodeScalar($0)) : "." })
}
