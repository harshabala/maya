import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(SidebarItem.allCases, selection: $model.selection) { item in
                Text(item.rawValue).tag(item)
            }
            .navigationTitle("Maya")
        } detail: {
            switch model.selection {
            case .overview:
                OverviewView()
            case .liveData:
                LiveDataView()
            case .replay:
                ReplayLabView()
            default:
                ContentUnavailableView(
                    model.selection.rawValue,
                    systemImage: "ellipsis.circle",
                    description: Text("This pane waits on a later read-only milestone. No vehicle writes in this version.")
                )
            }
        }
    }
}

struct OverviewView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Maya")
                    .font(.largeTitle)
                Text(model.connectedSubtitle)
                    .foregroundStyle(.secondary)
                Label("No changes will be made", systemImage: "lock.fill")
                    .foregroundStyle(.secondary)
                Text(model.ipcLabel)
                    .font(.callout)
                    .foregroundStyle(.secondary)

                GroupBox("Vehicle") {
                    LabeledContent("Health", value: "Unknown — no baseline")
                    LabeledContent("Core IPC", value: model.ipcLabel)
                    LabeledContent("Connection", value: model.connectionLabel)
                    LabeledContent("Write capable", value: model.writeCapable ? "Yes" : "No")
                    LabeledContent("Transmitting", value: model.transmitting ? "Yes" : "No")
                    LabeledContent("Last session", value: model.lastSessionSummary)
                }

                Text("Scan Maya is disabled until a real listen-only CANable session exists. Use Replay Lab with the synthetic fixture, or plug the adapter and follow the bring-up runbook.")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                Button("Scan Maya") {}
                    .disabled(true)
                    .help("Live scan is enabled after CANable listen-only bring-up.")
            }
            .padding(24)
            .frame(maxWidth: 720, alignment: .leading)
        }
    }
}

struct LiveDataView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Live Data")
                .font(.title2)
            Text("Raw RX only. Nothing is decoded as a measurement yet.")
                .foregroundStyle(.secondary)
            if model.frames.isEmpty {
                ContentUnavailableView(
                    "No frames",
                    systemImage: "waveform.path.ecg",
                    description: Text("Load a fixture in Replay Lab or capture listen-only from the CANable.")
                )
            } else {
                Table(model.frames) {
                    TableColumn("ID", value: \.arbitrationId)
                    TableColumn("DLC") { row in Text("\(row.dlc)") }
                    TableColumn("Data", value: \.dataHex)
                    TableColumn("Dir", value: \.direction)
                }
            }
        }
        .padding(24)
    }
}

struct ReplayLabView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Replay Lab")
                .font(.title2)
            Text("Offline. Uses the same CanSource path as a future serial capture. Synthetic fixtures are not Maya evidence.")
                .foregroundStyle(.secondary)
            LabeledContent("Fixture", value: model.fixtureHint)
            Button("Load synthetic MQB idle") {
                model.applyReplay(
                    frameCount: 12,
                    rows: [
                        FrameRow(timestampNs: 0, arbitrationId: "0x100", dlc: 8, dataHex: "0000000000000000", direction: "rx"),
                        FrameRow(timestampNs: 1, arbitrationId: "0x280", dlc: 8, dataHex: "0500000000000000", direction: "rx"),
                        FrameRow(timestampNs: 2, arbitrationId: "0x6B0", dlc: 8, dataHex: "0B00000000000000", direction: "rx"),
                    ]
                )
            }
            Text("When maya-core is launched from the app, this button will call replay.load instead of using preview rows.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: 720, alignment: .leading)
    }
}
