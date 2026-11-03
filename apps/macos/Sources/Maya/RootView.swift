import MayaKit
import SwiftUI

// MARK: - Root View

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(SidebarItem.allCases, selection: $model.selection) { item in
                Label(item.rawValue, systemImage: item.iconName)
                    .tag(item)
            }
            .navigationTitle("Maya")
            .listStyle(.sidebar)
        } detail: {
            VStack(spacing: 0) {
                SafetyTripwireHeader()

                Group {
                    switch model.selection {
                    case .overview:
                        EnhancedOverviewView()
                    case .liveData:
                        EnhancedLiveDataView()
                    case .replay:
                        EnhancedReplayLabView()
                    default:
                        ContentUnavailableView(
                            model.selection.rawValue,
                            systemImage: "ellipsis.circle",
                            description: Text("This pane waits on a later read-only milestone. No vehicle writes in this version.")
                        )
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(MayaTheme.canvasAsphalt.ignoresSafeArea())
        }
    }
}

// MARK: - Enhanced Overview View

struct EnhancedOverviewView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Header & Primary Observer Guarantee
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .center) {
                        Text("Maya")
                            .font(.largeTitle)
                            .fontWeight(.bold)
                            .foregroundStyle(MayaTheme.textPrimary)
                            .accessibilityAddTraits(.isHeader)

                        Spacer()

                        Label("No changes will be made", systemImage: "lock.fill")
                            .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                            .foregroundStyle(MayaTheme.skodaGreen)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(MayaTheme.skodaGreen.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(MayaTheme.skodaGreen.opacity(0.35), lineWidth: 1)
                            )
                            .accessibilityLabel("Observer mode. No changes will be made to the car.")
                    }

                    Text(model.connectedSubtitle)
                        .font(.subheadline)
                        .foregroundStyle(MayaTheme.textMuted)
                }

                // Vehicle Spec Card
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        Image(systemName: "car.fill")
                            .foregroundStyle(MayaTheme.skodaGreen)
                        Text("VEHICLE SPECIFICATION")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(MayaTheme.textMuted)
                        Spacer()
                        Text("MQB 5E")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(MayaTheme.panelWell)
                            .foregroundStyle(MayaTheme.phosphorCyan)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Škoda Octavia L&K 1.8 TSI (5E / MQB)")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(MayaTheme.textPrimary)
                        Text("CJSA EA888 Gen 3 (132 kW / 180 PS) • DQ200 DSG (0CW 7-Speed)")
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundStyle(MayaTheme.textMuted)
                    }

                    Divider().overlay(MayaTheme.borderMachined)

                    Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 10) {
                        GridRow {
                            LabeledSpec(label: "Platform", value: "MQB A (Modularer Querbaukasten)")
                            LabeledSpec(label: "CAN Architecture", value: "J533 Gateway • Dual 500 kbit/s")
                        }
                        GridRow {
                            LabeledSpec(label: "Engine ECU", value: "Simos 18.1 CJSA")
                            LabeledSpec(label: "Diagnostics Mode", value: "Strict Observer / Passive Listen")
                        }
                    }
                }
                .cockpitCard()

                // Cockpit Metric Matrix
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        Image(systemName: "gauge.with.needle.fill")
                            .foregroundStyle(MayaTheme.phosphorCyan)
                        Text("COCKPIT METRIC MATRIX")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(MayaTheme.textMuted)
                    }

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        MetricTile(
                            title: "DAEMON IPC STATE",
                            value: model.ipcLabel,
                            systemImage: "terminal.fill",
                            accentColor: ipcStatusColor
                        )
                        MetricTile(
                            title: "CONNECTION STATE",
                            value: model.connectionLabel,
                            systemImage: "point.3.filled.connected.trianglepath",
                            accentColor: connectionStatusColor
                        )
                        MetricTile(
                            title: "CAN BITRATE",
                            value: "500 kbit/s",
                            subtitle: "MQB Powertrain / Diagnostic Standard",
                            systemImage: "waveform.path",
                            accentColor: MayaTheme.phosphorCyan
                        )
                        MetricTile(
                            title: "LAST SESSION SUMMARY",
                            value: model.lastSessionSummary,
                            systemImage: "clock.arrow.circlepath",
                            accentColor: MayaTheme.textMuted
                        )
                    }

                    // Telemetry & Safety Boundary LabeledContent List
                    VStack(spacing: 8) {
                        CockpitLabeledRow(label: "Health", value: "Unknown — no baseline")
                        CockpitLabeledRow(label: "Core", value: model.ipcLabel)
                        if let version = model.coreVersion {
                            CockpitLabeledRow(label: "Core version", value: version)
                        }
                        CockpitLabeledRow(label: "Connection", value: model.connectionLabel)
                        CockpitLabeledRow(
                            label: "Write capable",
                            value: model.writeCapable ? "Yes" : "No",
                            valueColor: model.writeCapable ? MayaTheme.alertRed : MayaTheme.skodaGreen
                        )
                        CockpitLabeledRow(
                            label: "Transmitting",
                            value: model.transmitting ? "Yes" : "No",
                            valueColor: model.transmitting ? MayaTheme.alertRed : MayaTheme.skodaGreen
                        )
                        CockpitLabeledRow(label: "Last session", value: model.lastSessionSummary)
                    }
                    .padding(12)
                    .background(MayaTheme.panelWell)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(MayaTheme.borderMachined, lineWidth: 1)
                    )
                }
                .cockpitCard()

                // Error Retry Card
                if case .error = model.ipcState {
                    HStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(MayaTheme.alertRed)
                        Text("Core connection error. Start maya-core again.")
                            .font(.callout)
                            .foregroundStyle(MayaTheme.alertRed)
                        Spacer()
                        Button("Retry connection") {
                            Task { await model.connectAutomatically() }
                        }
                        .help("Start maya-core again")
                    }
                    .cockpitCard(isWarning: true)
                }

                // Physical CANable Link Card
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        Image(systemName: "cable.connector")
                            .foregroundStyle(MayaTheme.tripwireAmber)
                        Text("PHYSICAL CANABLE LINK")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(MayaTheme.textMuted)
                        Spacer()
                        Text("STANDBY / PASSIVE")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(MayaTheme.panelWell)
                            .foregroundStyle(MayaTheme.tripwireAmber)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }

                    Text("Scan Maya is disabled until a real listen-only CANable session exists. Use Replay Lab with a synthetic fixture, or plug the adapter and follow the bring-up runbook.")
                        .font(.callout)
                        .foregroundStyle(MayaTheme.textMuted)

                    HStack {
                        Button("Scan Maya") {}
                            .disabled(true)
                            .help("Live scan is enabled after CANable listen-only bring-up.")
                            .accessibilityHint("Unavailable until listen-only adapter bring-up.")

                        Spacer()

                        Text("CANable 2.0 / Candlelight (Listen-Only)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(MayaTheme.textMuted)
                    }
                }
                .cockpitCard()
            }
            .padding(24)
            .frame(maxWidth: 820, alignment: .leading)
        }
    }

    private var ipcStatusColor: Color {
        switch model.ipcState {
        case .connected: return MayaTheme.skodaGreen
        case .connecting: return MayaTheme.tripwireAmber
        case .disconnected: return MayaTheme.textMuted
        case .error: return MayaTheme.alertRed
        }
    }

    private var connectionStatusColor: Color {
        switch model.connection {
        case .canActiveObserver: return MayaTheme.skodaGreen
        case .replay: return MayaTheme.phosphorCyan
        case .adapterConnectedBusInactive: return MayaTheme.tripwireAmber
        case .adapterDisconnected: return MayaTheme.textMuted
        }
    }
}

// MARK: - Enhanced Live Data View

struct EnhancedLiveDataView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Live Data")
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundStyle(MayaTheme.textPrimary)
                        .accessibilityAddTraits(.isHeader)

                    Spacer()

                    if !model.frames.isEmpty {
                        Text("\(model.frames.count) BUFFERED")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(MayaTheme.skodaGreen.opacity(0.12))
                            .foregroundStyle(MayaTheme.skodaGreen)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .stroke(MayaTheme.skodaGreen.opacity(0.3), lineWidth: 1)
                            )
                    }
                }

                Text("Raw RX only. Nothing is decoded as a measurement yet.")
                    .font(.subheadline)
                    .foregroundStyle(MayaTheme.textMuted)
            }

            if model.frames.isEmpty {
                // Tactile radar/waveform empty state
                VStack(spacing: 20) {
                    Spacer()

                    RadarWaveformView()

                    VStack(spacing: 6) {
                        Text("No frames")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(MayaTheme.textPrimary)
                        Text("Load a fixture in Replay Lab or capture listen-only from the CANable.")
                            .font(.callout)
                            .foregroundStyle(MayaTheme.textMuted)
                            .multilineTextAlignment(.center)
                    }

                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .cockpitCard()
            } else {
                if model.frameCount > UInt64(model.frames.count) {
                    Text("Showing the last \(model.frames.count) of \(model.frameCount) frames.")
                        .font(.caption)
                        .foregroundStyle(MayaTheme.textMuted)
                }

                // Monospaced, high-contrast CAN frame inspector table
                Table(model.frames) {
                    TableColumn("ID") { row in
                        Text(row.arbitrationId)
                            .font(.system(.body, design: .monospaced).bold())
                            .foregroundStyle(MayaTheme.busCyan)
                    }
                    .width(min: 70, ideal: 90)

                    TableColumn("DLC") { row in
                        Text("\(row.dlc)")
                            .font(.system(.body, design: .monospaced))
                            .foregroundStyle(MayaTheme.textMuted)
                    }
                    .width(min: 40, ideal: 50)

                    TableColumn("Data") { row in
                        Text(formatHexPayload(row.dataHex))
                            .font(.system(.body, design: .monospaced))
                            .foregroundStyle(MayaTheme.textPrimary)
                    }
                    .width(min: 160, ideal: 220)

                    TableColumn("Dir") { row in
                        Text(row.direction.uppercased())
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(MayaTheme.skodaGreen.opacity(0.18))
                            .foregroundStyle(MayaTheme.skodaGreen)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                    .width(min: 50, ideal: 60)
                }
                .accessibilityLabel("Received CAN frames")
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(MayaTheme.borderMachined, lineWidth: 1)
                )
            }
        }
        .padding(24)
    }
}

// MARK: - Enhanced Replay Lab View

struct EnhancedReplayLabView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Header
                VStack(alignment: .leading, spacing: 4) {
                    Text("Replay Lab")
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundStyle(MayaTheme.textPrimary)
                        .accessibilityAddTraits(.isHeader)

                    Text("Offline. Uses the same CanSource path as a serial capture. Synthetic fixtures are not Maya evidence.")
                        .font(.subheadline)
                        .foregroundStyle(MayaTheme.textMuted)
                }

                // Fixtures Picker Section
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        Image(systemName: "play.rectangle.fill")
                            .foregroundStyle(MayaTheme.phosphorCyan)
                        Text("SIMULATED FIXTURES")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(MayaTheme.textMuted)
                    }

                    if !model.isConnected {
                        Text(model.ipcLabel)
                            .font(.callout)
                            .foregroundStyle(MayaTheme.textMuted)
                    } else if model.fixtures.isEmpty {
                        Text("No fixtures found under fixtures/simulated.")
                            .font(.callout)
                            .foregroundStyle(MayaTheme.textMuted)
                    } else {
                        VStack(spacing: 8) {
                            ForEach(model.fixtures, id: \.self) { path in
                                let name = URL(fileURLWithPath: path).lastPathComponent
                                HStack {
                                    Image(systemName: "doc.text.fill")
                                        .font(.system(size: 13))
                                        .foregroundStyle(MayaTheme.phosphorCyan)

                                    Text(name)
                                        .font(.system(.body, design: .monospaced).weight(.medium))
                                        .foregroundStyle(MayaTheme.textPrimary)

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
                                .padding(12)
                                .background(MayaTheme.panelWell)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(MayaTheme.borderMachined, lineWidth: 1)
                                )
                            }
                        }
                    }
                }
                .cockpitCard()

                // Error Message if present
                if let error = model.lastError {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .foregroundStyle(MayaTheme.alertRed)
                        .accessibilityLabel("Error: \(error)")
                        .cockpitCard(isWarning: true)
                }

                // Recorded Sessions Section
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        Image(systemName: "clock.arrow.circlepath")
                            .foregroundStyle(MayaTheme.skodaGreen)
                        Text("RECORDED SESSIONS")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(MayaTheme.textMuted)
                    }

                    if model.sessions.isEmpty {
                        Text("No sessions recorded for this vehicle yet.")
                            .font(.callout)
                            .foregroundStyle(MayaTheme.textMuted)
                    } else {
                        VStack(spacing: 8) {
                            ForEach(model.sessions) { s in
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(s.startedAt)
                                            .font(.system(.body, design: .monospaced).weight(.semibold))
                                            .foregroundStyle(MayaTheme.textPrimary)

                                        HStack(spacing: 8) {
                                            Text(s.sourceKind.uppercased())
                                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(MayaTheme.phosphorCyan.opacity(0.15))
                                                .foregroundStyle(MayaTheme.phosphorCyan)
                                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

                                            Text("\(s.frameCount) frames")
                                                .font(.system(.caption, design: .monospaced))
                                                .foregroundStyle(MayaTheme.textMuted)

                                            Text("RX ONLY")
                                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(MayaTheme.skodaGreen.opacity(0.15))
                                                .foregroundStyle(MayaTheme.skodaGreen)
                                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                        }
                                    }

                                    Spacer()
                                }
                                .padding(12)
                                .background(MayaTheme.panelWell)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(MayaTheme.borderMachined, lineWidth: 1)
                                )
                                .accessibilityElement(children: .combine)
                                .accessibilityLabel("\(s.startedAt), \(s.sourceKind), \(s.frameCount) frames, RX only")
                            }
                        }
                    }
                }
                .cockpitCard()
            }
            .padding(24)
            .frame(maxWidth: 820, alignment: .leading)
        }
    }
}

// MARK: - Compatibility Typealiases

typealias OverviewView = EnhancedOverviewView
typealias LiveDataView = EnhancedLiveDataView
typealias ReplayLabView = EnhancedReplayLabView

// MARK: - Supporting Cockpit Components

struct MetricTile: View {
    let title: String
    let value: String
    var subtitle: String? = nil
    let systemImage: String
    let accentColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 11))
                    .foregroundStyle(accentColor)
                Text(title)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(MayaTheme.textMuted)
            }

            Text(value)
                .font(.system(.body, design: .monospaced).weight(.semibold))
                .foregroundStyle(MayaTheme.textPrimary)
                .lineLimit(2)

            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(MayaTheme.textMuted)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MayaTheme.panelWell)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(MayaTheme.borderMachined, lineWidth: 1)
        )
    }
}

struct LabeledSpec: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(MayaTheme.textMuted)
            Text(value)
                .font(.system(.callout, design: .monospaced).weight(.semibold))
                .foregroundStyle(MayaTheme.textPrimary)
        }
    }
}

struct CockpitLabeledRow: View {
    let label: String
    let value: String
    var valueColor: Color = MayaTheme.textPrimary

    var body: some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundStyle(MayaTheme.textMuted)
            Spacer()
            Text(value)
                .font(.system(.caption, design: .monospaced).weight(.medium))
                .foregroundStyle(valueColor)
        }
    }
}

struct RadarWaveformView: View {
    @State private var isSpinning: Bool = false

    var body: some View {
        ZStack {
            // Concentric radar grid rings
            Circle()
                .stroke(MayaTheme.borderMachined, lineWidth: 1)
                .frame(width: 140, height: 140)

            Circle()
                .stroke(MayaTheme.borderMachined.opacity(0.6), lineWidth: 1)
                .frame(width: 95, height: 95)

            Circle()
                .stroke(MayaTheme.borderMachined.opacity(0.35), lineWidth: 1)
                .frame(width: 50, height: 50)

            // Crosshairs
            Rectangle()
                .fill(MayaTheme.borderMachined.opacity(0.4))
                .frame(width: 140, height: 1)

            Rectangle()
                .fill(MayaTheme.borderMachined.opacity(0.4))
                .frame(width: 1, height: 140)

            // Sweeping radar scan line
            AngularGradient(
                gradient: Gradient(colors: [MayaTheme.skodaGreen.opacity(0.35), .clear]),
                center: .center
            )
            .frame(width: 140, height: 140)
            .clipShape(Circle())
            .rotationEffect(.degrees(isSpinning ? 360 : 0))
            .onAppear {
                withAnimation(.linear(duration: 4.0).repeatForever(autoreverses: false)) {
                    isSpinning = true
                }
            }

            // Waveform sensor symbol
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(MayaTheme.skodaGreen)
        }
        .padding(.vertical, 16)
    }
}
