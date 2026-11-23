import Foundation

public struct TwinAdaptation: Decodable, Equatable, Identifiable, Sendable {
    public var channel: String
    public var name: String
    public var value: Int
    public var unit: String
    public var min: Int
    public var max: Int
    public var synthetic: Bool
    public var id: String { channel }
}

/// A controller in the twin. A field the snapshot does not know is the string "unknown".
public struct TwinController: Decodable, Equatable, Identifiable, Sendable {
    public var logicalAddress: String
    public var role: String
    public var addressSource: String
    public var synthetic: Bool
    public var partNumber: String
    public var softwareVersion: String
    public var coding: String
    public var adaptations: [TwinAdaptation]?
    public var id: String { logicalAddress }

    private enum CodingKeys: String, CodingKey {
        case logicalAddress, role, addressSource, synthetic, partNumber, softwareVersion, coding, adaptations
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        logicalAddress = try c.decode(String.self, forKey: .logicalAddress)
        role = try c.decode(String.self, forKey: .role)
        addressSource = try c.decode(String.self, forKey: .addressSource)
        synthetic = try c.decode(Bool.self, forKey: .synthetic)
        partNumber = try c.decode(String.self, forKey: .partNumber)
        softwareVersion = try c.decode(String.self, forKey: .softwareVersion)
        coding = try c.decode(String.self, forKey: .coding)
        adaptations = try? c.decode([TwinAdaptation].self, forKey: .adaptations)
    }

    /// A known value, or nil. "unknown" is never shown as if it were a value.
    public static func known(_ s: String) -> String? { s == "unknown" ? nil : s }
}

public struct TwinSnapshot: Decodable, Equatable, Sendable {
    public var twinId: String
    public var label: String
    public var placeholder: Bool
    public var readFromCar: Bool
    public var revision: Int
    public var controllers: [TwinController]
}

public struct TwinChange: Decodable, Equatable, Sendable {
    public var controller: String
    public var channel: String
    public var before: Int
    public var after: Int
}

public struct TwinState: Decodable, Equatable, Sendable {
    public var twin: TwinSnapshot
    public var journal: [TwinChange]
    public var canRollBack: Bool
    public var catalogueLoaded: Bool
}

public struct PlanFrame: Decodable, Equatable, Identifiable, Sendable {
    public var purpose: String
    public var payloadHex: String
    public var canId: String?
    public var note: String
    public var id: String { purpose + payloadHex }
}

/// Verified is Ok. Anything else is Info, the unknown token. The two must not share Watch.
public enum VerificationTone: String, Equatable, Sendable {
    case ok, info, watch, fault

    public static func mark(_ verification: String) -> VerificationTone {
        verification == "verified" ? .ok : .info
    }
}

public struct RehearsedPlan: Decodable, Equatable, Sendable {
    public var requestText: String
    public var operationId: String
    public var operationTitle: String
    public var verification: String
    public var needsSource: String?
    public var synthetic: Bool
    public var syntheticNote: String
    public var unit: String
    public var current: Int
    public var proposed: Int
    public var frames: [PlanFrame]
    public var predictedResponse: PlanFrame
    public var readback: Int
    public var matchedPrediction: Bool
    public var change: TwinChange
    public var risk: String
    public var rollback: String
    public var banner: String
    public var realCarFramesAllowed: Bool
    public var realCarRefusal: String

    public func value(_ n: Int) -> String { "\(n) \(unit)" }
}

/// The result of asking for a change. Only `plan` carries a plan.
public struct PlanOutcome: Decodable, Equatable, Sendable {
    public var kind: String
    public var message: String?
    public var operationTitle: String?
    public var plan: RehearsedPlan?

    public var isPlan: Bool { kind == "plan" && plan != nil }
    public static let noMatchText = "Maya has no operation for that yet."
}

public enum TwinLabels {
    public static let placeholder = "Placeholder, not read from the car"
    public static let rehearsed = "Rehearsed on the twin. Nothing was sent to the car."
}

extension CoreClient {
    public func twinState() throws -> TwinState { try call("twin.get") }
    public func rehearse(_ text: String) throws -> PlanOutcome {
        try call("plan.rehearse", params: ["text": text])
    }
    public func twinRollback() throws {
        struct R: Decodable { var rolledBack: Bool }
        _ = try call("twin.rollback", as: R.self)
    }
}
