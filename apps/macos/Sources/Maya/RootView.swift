import MayaKit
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
                    .accessibilityAddTraits(.isHeader)
                Text(model.connectedSubtitle)
                    .foregroundStyle(.secondary)
                Label("No changes will be made", systemImage: "lock.fill")
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Observer mode. No changes will be made to the car.")

                GroupBox("Vehicle") {
                    LabeledContent("Health", value: "Unknown — no baseline")
                    LabeledContent("Core", value: model.ipcLabel)
                    if let version = model.coreVersion {
                        LabeledContent("Core version", value: version)
                    }
                    LabeledContent("Connection", value: model.connectionLabel)
                    LabeledContent("Write capable", value: model.writeCapable ? "Yes" : "No")
                    LabeledContent("Transmitting", value: model.transmitting ? "Yes" : "No")
                    LabeledContent("Last session", value: model.lastSessionSummary)
                }

                if case .error = model.ipcState {
                    Button("Retry connection") {
                        Task { await model.connectAutomatically() }
                    }
                    .help("Start maya-core again")
                }

                Text("Scan Maya is disabled until a real listen-only CANable session exists. Use Replay Lab with a synthetic fixture, or plug the adapter and follow the bring-up runbook.")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                Button("Scan Maya") {}
                    .disabled(true)
                    .help("Live scan is enabled after CANable listen-only bring-up.")
                    .accessibilityHint("Unavailable until listen-only adapter bring-up.")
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
                .accessibilityAddTraits(.isHeader)
            Text("Raw RX only. Nothing is decoded as a measurement yet.")
                .foregroundStyle(.secondary)
            if model.frames.isEmpty {
                ContentUnavailableView(
                    "No frames",
                    systemImage: "waveform.path.ecg",
                    description: Text("Load a fixture in Replay Lab or capture listen-only from the CANable.")
                )
            } else {
                if model.frameCount > UInt64(model.frames.count) {
                    Text("Showing the last \(model.frames.count) of \(model.frameCount) frames.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Table(model.frames) {
                    TableColumn("ID", value: \.arbitrationId)
                    TableColumn("DLC") { row in Text("\(row.dlc)") }
                    TableColumn("Data") { row in
                        Text(row.dataHex).font(.body.monospaced())
                    }
                    TableColumn("Dir", value: \.direction)
                }
                .accessibilityLabel("Received CAN frames")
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
                .accessibilityAddTraits(.isHeader)
            Text("Offline. Uses the same CanSource path as a serial capture. Synthetic fixtures are not Maya evidence.")
                .foregroundStyle(.secondary)

            GroupBox("Fixtures") {
                if !model.isConnected {
                    Text(model.ipcLabel).foregroundStyle(.secondary)
                } else if model.fixtures.isEmpty {
                    Text("No fixtures found under fixtures/simulated.").foregroundStyle(.secondary)
                } else {
                    ForEach(model.fixtures, id: \.self) { path in
                        let name = URL(fileURLWithPath: path).lastPathComponent
                        HStack {
                            Text(name).font(.body.monospaced())
                            Spacer()
                            Button("Load") {
                                Task {
                                    await model.loadFixture(path)
                                    model.selection = .liveData
                                }
                            }
                            .disabled(model.busy)
                            .accessibilityLabel("Load fixture \(name)")
                        }
                    }
                }
            }

            if let error = model.lastError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
                    .accessibilityLabel("Error: \(error)")
            }

            GroupBox("Sessions") {
                if model.sessions.isEmpty {
                    Text("No sessions recorded for this vehicle yet.").foregroundStyle(.secondary)
                } else {
                    ForEach(model.sessions) { s in
                        LabeledContent(s.startedAt, value: "\(s.sourceKind) • \(s.frameCount) frames • RX only")
                            .accessibilityElement(children: .combine)
                    }
                }
            }
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: 720, alignment: .leading)
    }
}
