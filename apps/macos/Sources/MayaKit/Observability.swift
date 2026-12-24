import Foundation

/// State of one signal in `observability.get_map`. The core assigns it; the app never infers one.
public enum ObservabilityState: String, Decodable, Sendable, CaseIterable {
    case decodedLive = "decoded_live"
    case decodedFromRecording = "decoded_from_recording"
    case needsReadRequest = "needs_read_request"
    case definedNotSeen = "defined_not_seen"
    case notInPack = "not_in_pack"

    public var label: String {
        switch self {
        case .decodedLive: return "decoded live"
        case .decodedFromRecording: return "decoded from recording"
        case .needsReadRequest: return "needs a read request (Stage 3)"
        case .definedNotSeen: return "defined, not seen in this capture"
        case .notInPack: return "not in pack"
        }
    }

    public var isDecoded: Bool { self == .decodedLive || self == .decodedFromRecording }

    /// The same words as `label`, set as a heading or a choice.
    public var title: String {
        switch self {
        case .decodedLive: return "Decoded live"
        case .decodedFromRecording: return "Decoded from recording"
        case .needsReadRequest: return "Needs a read request"
        case .definedNotSeen: return "Defined, not seen"
        case .notInPack: return "Not in pack"
        }
    }

    /// An icon per state, so a state is never told apart by colour alone.
    public var icon: IconName {
        switch self {
        case .decodedLive: return .broadcast
        case .decodedFromRecording: return .filmStrip
        case .needsReadRequest: return .hourglass
        case .definedNotSeen: return .eyeSlash
        case .notInPack: return .question
        }
    }

    /// One sentence on what the state means, for the legend and hover help.
    public var explanation: String {
        switch self {
        case .decodedLive: return "Decoded from a live listen-only capture of the car."
        case .decodedFromRecording: return "Decoded from a recording or simulator run, not read live from the car."
        case .needsReadRequest: return "A pack defines it, but it exists only as the answer to a request. Maya sends none before Stage 3."
        case .definedNotSeen: return "A pack defines this broadcast signal, but no matching frame is in the capture held."
        case .notInPack: return "Maya needs it, but no loaded pack defines it, so Maya does not guess where it is."
        }
    }
}

public struct ObservabilityStage: Decodable, Equatable, Sendable {
    public var number: Int
    public var key: String
    public var name: String
    public var summary: String
    public init(number: Int, key: String, name: String, summary: String) {
        self.number = number; self.key = key; self.name = name; self.summary = summary
    }
}

public struct ObservabilityCapture: Decodable, Equatable, Sendable {
    public var sourceKind: String?
    public var frameCount: UInt64
    public var firstNs: UInt64?
    public var lastNs: UInt64?
    public init(sourceKind: String?, frameCount: UInt64, firstNs: UInt64?, lastNs: UInt64?) {
        self.sourceKind = sourceKind; self.frameCount = frameCount; self.firstNs = firstNs; self.lastNs = lastNs
    }
}

public struct ObservabilityDefinedBy: Decodable, Equatable, Sendable {
    public var packId: String
    public var packVersion: String
    public var identifier: String
    public var verification: String?
}

public struct ObservabilitySource: Decodable, Equatable, Sendable {
    public var kind: String
    public var canId: UInt32?
    public var extended: Bool?
    public var id: String?

    /// "0x086", "PID 0x05" or "DID 0xF190", as the pack states it.
    public var summary: String {
        switch kind {
        case "can_frame": return canId.map { "CAN 0x" + String($0, radix: 16, uppercase: true) } ?? "CAN frame"
        case "obd_pid": return "PID \(id ?? "?")"
        case "did": return "DID \(id ?? "?")"
        default: return kind
        }
    }
}

/// The frame a decoded value was read from.
public struct ObservabilityEvidence: Decodable, Equatable, Sendable {
    public var frameIndex: Int
    public var timestampNs: UInt64
    public var canId: String
    public var dataHex: String
    public init(frameIndex: Int, timestampNs: UInt64, canId: String, dataHex: String) {
        self.frameIndex = frameIndex; self.timestampNs = timestampNs; self.canId = canId; self.dataHex = dataHex
    }
}

public struct ObservabilitySignal: Decodable, Equatable, Identifiable, Sendable {
    public var id: String
    public var key: String
    public var name: String
    public var state: ObservabilityState
    public var stateLabel: String
    public var reason: String
    public var definedBy: ObservabilityDefinedBy?
    public var source: ObservabilitySource?
    public var retrieval: String?
    public var sensorType: String?
    public var unit: String?
    public var updateRateHz: Double?
    public var lastSeenNs: UInt64?
    public var sampleCount: UInt64
    public var value: Double?
    public var evidence: ObservabilityEvidence?

    public init(
        id: String, key: String, name: String, state: ObservabilityState, stateLabel: String, reason: String,
        definedBy: ObservabilityDefinedBy?, source: ObservabilitySource?, retrieval: String?, sensorType: String?,
        unit: String?, updateRateHz: Double?, lastSeenNs: UInt64?, sampleCount: UInt64, value: Double?,
        evidence: ObservabilityEvidence?
    ) {
        self.id = id; self.key = key; self.name = name; self.state = state; self.stateLabel = stateLabel
        self.reason = reason; self.definedBy = definedBy; self.source = source; self.retrieval = retrieval
        self.sensorType = sensorType; self.unit = unit; self.updateRateHz = updateRateHz
        self.lastSeenNs = lastSeenNs; self.sampleCount = sampleCount; self.value = value; self.evidence = evidence
    }

    /// The only way a view gets a number: a decoded state, a value and the frame it came from.
    /// Anything else is a dash with the reason, whatever else the payload carries.
    public var reading: Reading {
        guard state.isDecoded, let value, evidence != nil else {
            return .unavailable(reason, unit: unit)
        }
        return Reading(
            value: value,
            unit: unit,
            provenance: state == .decodedLive ? .live : .replay,
            source: ReadingSource(canId: evidence?.canId, identifier: definedBy?.identifier, definition: definedBy?.packId),
            state: .ok
        )
    }

    /// Ways this entry claims a reading it did not make. Empty means consistent.
    public var honestyViolations: [String] {
        var out: [String] = []
        if state.isDecoded {
            if value == nil || evidence == nil || lastSeenNs == nil || sampleCount == 0 {
                out.append("\(id): decoded without a value, evidence, last seen and samples")
            }
        } else if value != nil || evidence != nil || lastSeenNs != nil || updateRateHz != nil || sampleCount != 0 {
            out.append("\(id): '\(state.label)' carries a reading")
        }
        return out
    }
}

public struct ObservabilityMap: Decodable, Equatable, Sendable {
    public var stage: ObservabilityStage
    public var framesSent: UInt64
    public var capture: ObservabilityCapture
    public var signals: [ObservabilitySignal]
    public var packIssues: [String]

    public init(
        stage: ObservabilityStage, framesSent: UInt64, capture: ObservabilityCapture,
        signals: [ObservabilitySignal], packIssues: [String]
    ) {
        self.stage = stage; self.framesSent = framesSent; self.capture = capture
        self.signals = signals; self.packIssues = packIssues
    }

    public var honestyViolations: [String] { signals.flatMap(\.honestyViolations) }

    /// Stage and not-received lines for the always-on footer. A missing map stays unread;
    /// it never becomes Stage 1 or zero frames.
    public var planeChrome: PlaneChrome { PlaneChrome(map: self) }

    public func count(of state: ObservabilityState) -> Int {
        signals.filter { $0.state == state }.count
    }
}

/// What the footer may say about the open stage and frames in the capture that
/// Maya did not receive. Words only. A number appears only when
/// `observability.get_map` supplied it. This is not a transmit count.
public struct PlaneChrome: Equatable, Sendable {
    public var stage: String
    public var stageHelp: String
    public var framesSent: String
    public var framesSentHelp: String

    public init(map: ObservabilityMap?) {
        guard let map else {
            stage = "Stage not read"
            stageHelp = "Maya has not read the open stage from its service."
            framesSent = "Not received: not read"
            framesSentHelp = "Maya has not counted frames in the capture that it did not receive. Not read is not zero."
            return
        }
        stage = "Stage \(map.stage.number), \(map.stage.name)"
        stageHelp = map.stage.summary
        framesSent = "Not received: \(map.framesSent)"
        framesSentHelp = "Frames in the capture that Maya did not receive. Counted from the capture, not assumed."
    }
}

extension CoreClient {
    public func observabilityMap() throws -> ObservabilityMap {
        try call("observability.get_map")
    }
}
