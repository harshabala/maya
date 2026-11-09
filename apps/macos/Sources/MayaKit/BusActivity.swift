import Foundation

/// One arbitration ID's frames, placed on a shared time axis.
public struct BusLane: Equatable, Identifiable, Sendable {
    /// Arbitration ID as the core reported it, e.g. "0x288".
    public var id: String
    /// Each frame's position on the shared span, 0 (first frame) to 1 (last frame).
    public var offsets: [Double]

    public var count: Int { offsets.count }

    public init(id: String, offsets: [Double]) {
        self.id = id
        self.offsets = offsets
    }
}

/// Turns held frames into lanes for the bus trace. Pure, so it is tested without a view.
public enum BusActivity {
    /// Busiest IDs first (ties by ID), capped at `maxLanes`. Empty input gives no lanes.
    /// A zero span (one frame, or all frames at one instant) puts every frame at 0.5.
    public static func lanes(_ frames: [FrameRow], maxLanes: Int = 12) -> [BusLane] {
        guard !frames.isEmpty, maxLanes > 0 else { return [] }
        let stamps = frames.map(\.timestampNs)
        let first = stamps.min() ?? 0
        let span = Double((stamps.max() ?? 0) - first)
        var byId: [String: [Double]] = [:]
        for frame in frames {
            let offset = span > 0 ? Double(frame.timestampNs - first) / span : 0.5
            byId[frame.arbitrationId, default: []].append(offset)
        }
        return byId
            .map { BusLane(id: $0.key, offsets: $0.value.sorted()) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.id < $1.id }
            .prefix(maxLanes)
            .map { $0 }
    }

    /// Number of distinct arbitration IDs in the held frames.
    public static func distinctIds(_ frames: [FrameRow]) -> Int {
        Set(frames.map(\.arbitrationId)).count
    }
}

/// Time-of-day greeting for Home. No name and no exclamation mark (PRD §6.1, §12).
public enum Greeting {
    public static func text(hour: Int) -> String {
        switch hour {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        case 17..<24: return "Good evening"
        // Small hours: "Good evening" at 4 a.m. reads as a mistake, "Good night" as a goodbye.
        default: return "Hello"
        }
    }
}

extension Greeting {
    /// "Good evening, Harsha" when a name is set, "Good evening" otherwise.
    public static func text(hour: Int, name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? text(hour: hour) : "\(text(hour: hour)), \(trimmed)"
    }
}

/// One thing that really happened in this run, for Home's Recent activity.
public struct ActivityEvent: Identifiable, Equatable, Sendable {
    public enum Kind: String, Sendable {
        case coreConnected
        case coreUnreachable
        case coreDisconnected
        case replayLoaded
        case sessionRecorded

        public var title: String {
            switch self {
            case .coreConnected: return "Service connected"
            case .coreUnreachable: return "Service unreachable"
            case .coreDisconnected: return "Service disconnected"
            case .replayLoaded: return "Replay loaded"
            case .sessionRecorded: return "Session recorded"
            }
        }
    }

    public let id: UUID
    public let kind: Kind
    public let detail: String?
    public let date: Date

    public init(id: UUID = UUID(), kind: Kind, detail: String?, date: Date) {
        self.id = id
        self.kind = kind
        self.detail = detail
        self.date = date
    }
}
