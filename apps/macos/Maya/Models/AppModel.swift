import Foundation
import Observation

enum SidebarItem: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case health = "Health"
    case liveData = "Live Data"
    case faults = "Faults"
    case modules = "Modules"
    case features = "Features"
    case changes = "Changes"
    case research = "Research"
    case maintenance = "Maintenance"
    case replay = "Replay Lab"
    case settings = "Settings"

    var id: String { rawValue }
}

enum ConnectionKind: String {
    case adapterDisconnected = "Adapter disconnected"
    case adapterConnectedBusInactive = "Adapter connected / bus inactive"
    case canActiveObserver = "CAN active / observer"
    case replay = "Replay / simulator"
}

struct FrameRow: Identifiable, Hashable {
    var id: UInt64 { timestampNs ^ UInt64(arbitrationId.hashValue) }
    var timestampNs: UInt64
    var arbitrationId: String
    var dlc: UInt8
    var dataHex: String
    var direction: String
}

@Observable
final class AppModel {
    var selection: SidebarItem = .overview
    var writeCapable: Bool = false
    var transmitting: Bool = false
    var connection: ConnectionKind = .adapterDisconnected
    var connectedSubtitle: String = "2018 Škoda Octavia L&K • Offline"
    var lastSessionSummary: String = "No capture yet"
    var frameCount: UInt64 = 0
    var frames: [FrameRow] = []
    var fixtureHint: String = "fixtures/simulated/mqb-idle.jsonl"

    var connectionLabel: String { connection.rawValue }

    func applyReplay(frameCount: UInt64, rows: [FrameRow]) {
        self.frameCount = frameCount
        self.frames = rows
        self.connection = .replay
        self.connectedSubtitle = "2018 Škoda Octavia L&K • Replay"
        self.lastSessionSummary = "Replay \(frameCount) RX frames • listen-only"
        self.writeCapable = false
        self.transmitting = false
    }
}
