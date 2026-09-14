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
    var ipcState: CoreIpcState = .disconnected
    var selectedVehicleId: String = "maya"
    var core = CoreClient()

    var connectionLabel: String { connection.rawValue }

    var ipcLabel: String {
        switch ipcState {
        case .disconnected: return "Core disconnected"
        case .connecting: return "Connecting to maya-core…"
        case .connected: return "maya-core connected (stdio)"
        case .error(let msg): return "Core error: \(msg)"
        }
    }

    func connectToCore(binary: URL, repoRoot: URL) {
        ipcState = .connecting
        do {
            try core.startDaemon(
                binary: binary,
                extraEnvironment: ["MAYA_ROOT": repoRoot.path],
                storage: .persistent
            )
            ipcState = core.state
            if case .connected = ipcState {
                _ = try core.call(method: "core.hello")
                connectedSubtitle = "2018 Škoda Octavia L&K • Core online • simulator/replay only"
            }
        } catch {
            ipcState = .error(error.localizedDescription)
            core.stop()
        }
    }

    func disconnectCore() {
        _ = try? core.call(method: "core.shutdown")
        core.stop()
        ipcState = .disconnected
    }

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
