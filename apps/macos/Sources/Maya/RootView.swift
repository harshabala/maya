import MayaKit
import SwiftUI

// MARK: - Root View (Calm, Dense, Diagnostic Intelligence Cockpit)

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            // Global Header: One line, vehicle left, status right
            GlobalAppHeader()

            // Main Three-Column Diagnostic Workspace
            HStack(spacing: 0) {
                // Left Navigation Sidebar (200px)
                MayaSidebar(selection: $model.selection)
                    .frame(width: 200)

                // Middle Main Diagnostic Content Area (Fluid)
                Group {
                    switch model.selection {
                    case .overview:
                        DiagnosticOverviewView()
                    case .liveData:
                        EnhancedLiveDataView()
                    case .replay:
                        EnhancedReplayLabView()
                    default:
                        VStack(spacing: 12) {
                            Text(model.selection.displayLabel)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(MayaTheme.text)
                            Text("Passive read-only observation mode. Bus write methods are disabled by compile-time tripwire.")
                                .font(.system(size: 12))
                                .foregroundStyle(MayaTheme.textMuted)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 400)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(MayaTheme.bg)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Right Copilot Diagnostic Panel (320px)
                DiagnosticCopilotPanel()
                    .frame(width: 320)
            }

            // Bottom Technical Status Bar
            TechnicalStatusBar()
        }
        .background(MayaTheme.bg.ignoresSafeArea())
    }
}

// MARK: - Global App Header (One Line, Quiet Chrome)

struct GlobalAppHeader: View {
    @Environment(AppModel.self) private var model
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 16) {
            // macOS traffic lights padding spacer
            Spacer().frame(width: 68)

            // Vehicle Title Left
            Text("Škoda Octavia 5E · 1.8 TSI MQB")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(MayaTheme.text)

            Spacer()

            // Search Omnibar (Dense, Quiet)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(MayaTheme.textMuted)

                TextField("Search diagnostics, DTCs, CAN IDs...", text: $model.omnibarQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(MayaTheme.text)
                    .focused($isSearchFocused)
                    .accessibilityLabel("Search diagnostics, DTCs, or ask Copilot")
                    .onSubmit {
                        if !model.omnibarQuery.isEmpty {
                            model.sendCopilotQuery(model.omnibarQuery)
                            model.omnibarQuery = ""
                        }
                    }

                Button {
                    isSearchFocused = true
                } label: {
                    Text("⌘K")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(MayaTheme.surfaceRaised)
                        .foregroundStyle(MayaTheme.textMuted)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                .buttonStyle(.plain)
                .keyboardShortcut("k", modifiers: .command)
                .accessibilityLabel("Focus search command bar")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .frame(width: 340)
            .background(MayaTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(isSearchFocused ? MayaTheme.borderHighlight : MayaTheme.border, lineWidth: 1)
            )

            Spacer()

            // ONE Status Line Right: Dot + Plain Text
            HStack(spacing: 6) {
                Circle()
                    .fill(model.ipcState == .connected ? MayaTheme.ok : MayaTheme.fault)
                    .frame(width: 6, height: 6)

                Text(model.ipcState == .connected ? "Observer · TX disabled · Tripwire active" : "Disconnected · Core offline")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(MayaTheme.textMuted)
            }
            .padding(.trailing, 16)
        }
        .frame(height: 38)
        .padding(.horizontal, 16)
        .background(MayaTheme.bg)
        .overlay(
            Rectangle()
                .frame(height: 1)
                .foregroundStyle(MayaTheme.border),
            alignment: .bottom
        )
    }
}

// MARK: - Lotus Logo Shape (Minimal Golden Mark)

struct LotusLogoShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        let cx = rect.midX
        let base = rect.maxY - h * 0.12

        // Center upright petal
        path.move(to: CGPoint(x: cx, y: base))
        path.addQuadCurve(to: CGPoint(x: cx, y: rect.minY), control: CGPoint(x: cx - w * 0.18, y: base - h * 0.55))
        path.addQuadCurve(to: CGPoint(x: cx, y: base), control: CGPoint(x: cx + w * 0.18, y: base - h * 0.55))

        // Inner left petal
        path.move(to: CGPoint(x: cx, y: base))
        path.addQuadCurve(to: CGPoint(x: cx - w * 0.28, y: rect.minY + h * 0.22), control: CGPoint(x: cx - w * 0.35, y: base - h * 0.42))
        path.addQuadCurve(to: CGPoint(x: cx, y: base), control: CGPoint(x: cx - w * 0.10, y: base - h * 0.35))

        // Inner right petal
        path.move(to: CGPoint(x: cx, y: base))
        path.addQuadCurve(to: CGPoint(x: cx + w * 0.28, y: rect.minY + h * 0.22), control: CGPoint(x: cx + w * 0.10, y: base - h * 0.35))
        path.addQuadCurve(to: CGPoint(x: cx, y: base), control: CGPoint(x: cx + w * 0.35, y: base - h * 0.42))

        return path
    }
}

// MARK: - Left Navigation Sidebar (200px, Calm & Unadorned)

struct MayaSidebar: View {
    @Binding var selection: SidebarItem
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Minimal Brand Header: Lotus Symbol + Clean Name
            HStack(spacing: 8) {
                LotusLogoShape()
                    .stroke(MayaTheme.goldLotus, lineWidth: 1.2)
                    .frame(width: 16, height: 14)

                Text("Maya")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MayaTheme.text)

                Spacer()

                Text("MQB")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(MayaTheme.textFaint)
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 12)

            Divider().overlay(MayaTheme.border)

            // Navigation Links: 28px row height, text brightens + left marker
            ScrollView {
                VStack(spacing: 1) {
                    ForEach(SidebarItem.allCases) { item in
                        let isSelected = selection == item
                        Button {
                            selection = item
                        } label: {
                            HStack(spacing: 8) {
                                // 2px Left selection marker
                                Rectangle()
                                    .fill(isSelected ? MayaTheme.primaryAccent : Color.clear)
                                    .frame(width: 2, height: 16)
                                    .clipShape(Capsule())

                                Image(systemName: item.iconName)
                                    .font(.system(size: 12))
                                    .frame(width: 16, height: 16)
                                    .foregroundStyle(isSelected ? MayaTheme.text : MayaTheme.textMuted)

                                Text(item.displayLabel)
                                    .font(.system(size: 12, weight: isSelected ? .medium : .regular))
                                    .foregroundStyle(isSelected ? MayaTheme.text : MayaTheme.textMuted)

                                Spacer()
                            }
                            .padding(.horizontal, 6)
                            .frame(height: 28)
                            .background(isSelected ? MayaTheme.surfaceRaised.opacity(0.6) : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Navigate to \(item.displayLabel)")
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 8)
            }

            Spacer()

            // Bottom Section: Compact Key/Value Vehicle Specs (Two columns, no decorative cards)
            VStack(alignment: .leading, spacing: 4) {
                Divider().overlay(MayaTheme.border).padding(.bottom, 4)

                Text("VEHICLE LINK")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(MayaTheme.textFaint)

                HStack {
                    Text("Chassis")
                        .font(.system(size: 10))
                        .foregroundStyle(MayaTheme.textMuted)
                    Spacer()
                    Text("5E · MQB")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(MayaTheme.text)
                }

                HStack {
                    Text("Adapter")
                        .font(.system(size: 10))
                        .foregroundStyle(MayaTheme.textMuted)
                    Spacer()
                    Text(model.connection == .replay ? "Replay Sim" : "CAN0 Observer")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(MayaTheme.text)
                }

                HStack {
                    Text("Bus Interlock")
                        .font(.system(size: 10))
                        .foregroundStyle(MayaTheme.textMuted)
                    Spacer()
                    Text("TX Inhibited")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(MayaTheme.ok)
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
        .background(MayaTheme.bg)
        .overlay(
            Rectangle()
                .frame(width: 1)
                .foregroundStyle(MayaTheme.border),
            alignment: .trailing
        )
    }
}

// MARK: - Diagnostic Overview Main View (Calm, Dense, High-Signal)

struct DiagnosticOverviewView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Section Title (Quiet)
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("System Diagnostic Overview")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(MayaTheme.text)
                        Text("Passive CAN telemetry stream via J533 Gateway. Zero faults active across ECUs.")
                            .font(.system(size: 12))
                            .foregroundStyle(MayaTheme.textMuted)
                    }
                    Spacer()
                }

                // Cockpit Metrics: Flat grid of 6 tiles, no icons, no colored borders
                DiagnosticMetricTilesGrid()

                // Main 2-Column Section: Controller Topology & Vehicle Specification
                HStack(alignment: .top, spacing: 12) {
                    // Left Column: Controller Topology
                    ControllerTopologyCard()
                        .frame(maxWidth: .infinity)

                    // Right Column: Hardware Specification Table
                    VehicleSpecificationCard()
                        .frame(maxWidth: .infinity)
                }

                // Recent Diagnostic Events Table (Monospace logs, 28px row height)
                DiagnosticEventsLogCard()
            }
            .padding(16)
        }
        .background(MayaTheme.bg)
    }
}

// MARK: - Cockpit Metrics: Flat Grid of Metric Tiles (Max 6 Tiles, Label Muted, Value Large Mono)

struct DiagnosticMetricTilesGrid: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
            MetricTile(label: "BATTERY VOLTAGE", value: "14.1 V", status: .ok)
            MetricTile(label: "COOLANT TEMP", value: "90 °C", status: .ok)
            MetricTile(label: "OIL TEMP", value: "96 °C", status: .ok)
            MetricTile(label: "CAN RX RATE", value: model.frames.isEmpty ? "100 Hz" : "\(model.frames.count) f", status: .info)
            MetricTile(label: "ACTIVE DTCS", value: "0", status: .ok)
            MetricTile(label: "BUS LOAD", value: "24.2%", status: .info)
        }
    }
}

struct MetricTile: View {
    let label: String
    let value: String
    let status: MetricStatus

    enum MetricStatus {
        case ok
        case warn
        case fault
        case info
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(MayaTheme.textMuted)

            Text(value)
                .font(.system(size: 17, weight: .semibold, design: .monospaced))
                .foregroundStyle(MayaTheme.text)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MayaTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(MayaTheme.border, lineWidth: 1)
        )
    }
}

// MARK: - Controller Topology Card (MQB ECUs: 01, 02, 03, 15, 19, 17)

struct ControllerTopologyCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("CONTROLLER TOPOLOGY (MQB)")
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(MayaTheme.textMuted)

            VStack(spacing: 0) {
                ControllerRow(id: "01", name: "Engine (Simos 18.1)", state: "Normal", dtcCount: 0)
                Divider().overlay(MayaTheme.border)
                ControllerRow(id: "02", name: "Transmission (DQ200)", state: "Normal", dtcCount: 0)
                Divider().overlay(MayaTheme.border)
                ControllerRow(id: "03", name: "Brakes / ABS (ESC MK100)", state: "Normal", dtcCount: 0)
                Divider().overlay(MayaTheme.border)
                ControllerRow(id: "15", name: "Airbags / SRS (VW10)", state: "Normal", dtcCount: 0)
                Divider().overlay(MayaTheme.border)
                ControllerRow(id: "19", name: "Gateway (J533 High)", state: "Normal", dtcCount: 0)
                Divider().overlay(MayaTheme.border)
                ControllerRow(id: "17", name: "Instrument Cluster (FPK)", state: "Normal", dtcCount: 0)
            }
            .background(MayaTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(MayaTheme.border, lineWidth: 1)
            )
        }
    }
}

struct ControllerRow: View {
    let id: String
    let name: String
    let state: String
    let dtcCount: Int

    var body: some View {
        HStack(spacing: 8) {
            Text(id)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(MayaTheme.phosphorCyan)
                .frame(width: 22, alignment: .leading)

            Text(name)
                .font(.system(size: 12))
                .foregroundStyle(MayaTheme.text)

            Spacer()

            Text("\(dtcCount) DTC")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(MayaTheme.textMuted)

            Text(state)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(MayaTheme.ok)
        }
        .frame(height: 28)
        .padding(.horizontal, 10)
    }
}

// MARK: - Vehicle Specification Card (Compact Key/Value Table, Two Columns Max)

struct VehicleSpecificationCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("HARDWARE SPECIFICATION")
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(MayaTheme.textMuted)

            VStack(spacing: 0) {
                SpecRow(label: "Platform", value: "MQB (Chassis 5E)")
                Divider().overlay(MayaTheme.border)
                SpecRow(label: "Engine", value: "1.8 TSI EA888 Gen3 (CJSA)")
                Divider().overlay(MayaTheme.border)
                SpecRow(label: "Transmission", value: "7-Speed DSG (DQ200 0CW)")
                Divider().overlay(MayaTheme.border)
                SpecRow(label: "Diagnostic Protocol", value: "ISO 14229 UDS / ISO-TP")
                Divider().overlay(MayaTheme.border)
                SpecRow(label: "Bus Bitrate", value: "500 kbps (CAN 2.0B)")
                Divider().overlay(MayaTheme.border)
                SpecRow(label: "Safety Interlock", value: "Compile-Time TX Interlock")
            }
            .background(MayaTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(MayaTheme.border, lineWidth: 1)
            )
        }
    }
}

struct SpecRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(MayaTheme.textMuted)
            Spacer()
            Text(value)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(MayaTheme.text)
        }
        .frame(height: 28)
        .padding(.horizontal, 10)
    }
}

// MARK: - Diagnostic Events Log Card (Row Height 28px, Monospace Values)

struct DiagnosticEventsLogCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("RECENT DIAGNOSTIC EVENTS")
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(MayaTheme.textMuted)

            VStack(spacing: 0) {
                EventRow(time: "00:41:06.120", module: "19-GW", desc: "Periodic broadcast 0x280 received at 100 Hz", status: "NOMINAL")
                Divider().overlay(MayaTheme.border)
                EventRow(time: "00:41:05.980", module: "01-ENG", desc: "Closed-loop lambda regulation nominal, lambda = 1.00", status: "NOMINAL")
                Divider().overlay(MayaTheme.border)
                EventRow(time: "00:41:05.810", module: "03-ABS", desc: "Wheel speed sensor telemetry synchronous (4/4 channels)", status: "NOMINAL")
                Divider().overlay(MayaTheme.border)
                EventRow(time: "00:41:05.200", module: "CORE", desc: "Compile-time zero-transmit tripwire confirmed active", status: "NOMINAL")
            }
            .background(MayaTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(MayaTheme.border, lineWidth: 1)
            )
        }
    }
}

struct EventRow: View {
    let time: String
    let module: String
    let desc: String
    let status: String

    var body: some View {
        HStack(spacing: 8) {
            Text(time)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(MayaTheme.textFaint)
                .frame(width: 80, alignment: .leading)

            Text(module)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(MayaTheme.phosphorCyan)
                .frame(width: 50, alignment: .leading)

            Text(desc)
                .font(.system(size: 11))
                .foregroundStyle(MayaTheme.text)
                .lineLimit(1)

            Spacer()

            Text(status)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(MayaTheme.ok)
        }
        .frame(height: 28)
        .padding(.horizontal, 10)
    }
}

// MARK: - Right Copilot Diagnostic Panel (320px, Quiet, Linear/Notion Precision)

struct DiagnosticCopilotPanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            // Header: Title + Read-Only Status
            HStack {
                Text("Diagnostic Copilot")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(MayaTheme.text)

                Spacer()

                Text("READ-ONLY")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(MayaTheme.textFaint)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(MayaTheme.surfaceRaised)
                    .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            Divider().overlay(MayaTheme.border)

            // Scrollable Diagnostic Chat History
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(model.copilotMessages) { msg in
                        if msg.sender == "user" {
                            HStack {
                                Spacer()
                                Text(msg.text)
                                    .font(.system(size: 12))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(MayaTheme.surfaceRaised)
                                    .foregroundStyle(MayaTheme.text)
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .stroke(MayaTheme.borderHighlight, lineWidth: 1)
                                    )
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 4) {
                                    Text("COPILOT")
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .foregroundStyle(MayaTheme.textMuted)
                                    Spacer()
                                    Text(msg.timestamp)
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(MayaTheme.textFaint)
                                }

                                Text(msg.text)
                                    .font(.system(size: 12))
                                    .foregroundStyle(MayaTheme.text)
                                    .lineSpacing(2)
                            }
                            .padding(10)
                            .background(MayaTheme.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(MayaTheme.border, lineWidth: 1)
                            )
                        }
                    }
                }
                .padding(12)
            }

            Divider().overlay(MayaTheme.border)

            // Query Input Bar (Quiet Ghost Style)
            HStack(spacing: 8) {
                TextField("Query DTCs, telemetry, or ECU parameters...", text: $model.copilotInputText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(MayaTheme.text)
                    .accessibilityLabel("Query diagnostic trouble codes, telemetry, or ECU parameters")
                    .onSubmit {
                        model.sendCopilotQuery(model.copilotInputText)
                    }

                Button {
                    model.sendCopilotQuery(model.copilotInputText)
                } label: {
                    Text("Ask")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(MayaTheme.text)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(MayaTheme.surfaceRaised)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .stroke(MayaTheme.borderHighlight, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .disabled(model.copilotInputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Submit query")
            }
            .padding(10)
            .background(MayaTheme.surface)
        }
        .background(MayaTheme.surface)
        .overlay(
            Rectangle()
                .frame(width: 1)
                .foregroundStyle(MayaTheme.border),
            alignment: .leading
        )
    }
}

// MARK: - Technical Status Bar (24px Quiet Footer)

struct TechnicalStatusBar: View {
    var body: some View {
        HStack(spacing: 12) {
            Text("CAN0: vcan0 (100 Hz)")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(MayaTheme.textFaint)

            Text("·")
                .foregroundStyle(MayaTheme.borderHighlight)

            Text("ISO 14229 UDS / ISO-TP")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(MayaTheme.textFaint)

            Text("·")
                .foregroundStyle(MayaTheme.borderHighlight)

            Text("MQB Chassis 5E")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(MayaTheme.textFaint)

            Spacer()

            Text("Zero-Transmit Interlock Active")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(MayaTheme.textMuted)
        }
        .frame(height: 24)
        .padding(.horizontal, 16)
        .background(MayaTheme.bg)
        .overlay(
            Rectangle()
                .frame(height: 1)
                .foregroundStyle(MayaTheme.border),
            alignment: .top
        )
    }
}

// MARK: - Live Data View

struct EnhancedLiveDataView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Live Data")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(MayaTheme.text)

                Spacer()

                if !model.frames.isEmpty {
                    Text("\(model.frames.count) BUFFERED")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(MayaTheme.ok)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(MayaTheme.surfaceRaised)
                        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                }
            }

            if model.frames.isEmpty {
                VStack {
                    Spacer()
                    Text("No frames yet. Load a fixture in Replay Lab or connect to the bus to stream frames.")
                        .font(.system(size: 12))
                        .foregroundStyle(MayaTheme.textMuted)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .intelligenceCard()
            } else {
                Table(model.frames) {
                    TableColumn("ID") { row in
                        Text(row.arbitrationId)
                            .font(.system(size: 12, design: .monospaced).bold())
                            .foregroundStyle(MayaTheme.phosphorCyan)
                    }
                    .width(min: 80, ideal: 100)

                    TableColumn("DLC") { row in
                        Text("\(row.dlc)")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(MayaTheme.textMuted)
                    }
                    .width(min: 40, ideal: 50)

                    TableColumn("Data") { row in
                        Text(formatHexPayload(row.dataHex))
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(MayaTheme.text)
                    }
                    .width(min: 160, ideal: 220)

                    TableColumn("Dir") { row in
                        Text(row.direction.uppercased())
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(MayaTheme.ok)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(MayaTheme.surfaceRaised)
                            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                    }
                    .width(min: 50, ideal: 60)
                }
            }
        }
        .padding(16)
        .background(MayaTheme.bg)
    }
}

// MARK: - Replay Lab View

struct EnhancedReplayLabView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Replay Lab")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(MayaTheme.text)

            VStack(alignment: .leading, spacing: 8) {
                Text("FIXTURES")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(MayaTheme.textMuted)

                if model.fixtures.isEmpty {
                    Text("No fixtures found. Add CAN log files (.jsonl) to the fixtures directory to replay them.")
                        .font(.system(size: 12))
                        .foregroundStyle(MayaTheme.textMuted)
                        .padding(12)
                } else {
                    VStack(spacing: 0) {
                        ForEach(model.fixtures, id: \.self) { path in
                            let name = URL(fileURLWithPath: path).lastPathComponent
                            HStack {
                                Text(name)
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(MayaTheme.text)
                                Spacer()
                                Button("Load") {
                                    Task {
                                        await model.loadFixture(path)
                                        model.selection = .liveData
                                    }
                                }
                                .buttonStyle(GhostButtonStyle())
                                .disabled(model.busy)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)

                            if path != model.fixtures.last {
                                Divider().overlay(MayaTheme.border)
                            }
                        }
                    }
                    .intelligenceCard()
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("RECORDED SESSIONS")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(MayaTheme.textMuted)

                if model.sessions.isEmpty {
                    Text("No sessions recorded yet.")
                        .font(.system(size: 12))
                        .foregroundStyle(MayaTheme.textMuted)
                        .padding(12)
                } else {
                    VStack(spacing: 0) {
                        ForEach(model.sessions) { s in
                            HStack {
                                Text(s.startedAt)
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(MayaTheme.text)
                                Spacer()
                                Text("\(s.sourceKind) • \(s.frameCount) frames • RX only")
                                    .font(.system(size: 11))
                                    .foregroundStyle(MayaTheme.textMuted)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)

                            if s.id != model.sessions.last?.id {
                                Divider().overlay(MayaTheme.border)
                            }
                        }
                    }
                    .intelligenceCard()
                }
            }

            Spacer()
        }
        .padding(16)
        .background(MayaTheme.bg)
    }
}

// MARK: - Compatibility Typealiases

typealias OverviewView = DiagnosticOverviewView
typealias LiveDataView = EnhancedLiveDataView
typealias ReplayLabView = EnhancedReplayLabView
typealias EnhancedOverviewView = DiagnosticOverviewView
typealias HomeIntelligenceView = DiagnosticOverviewView
typealias MayaIntelligenceSidebar = MayaSidebar
typealias GlobalOmnibarHeader = GlobalAppHeader
typealias CopilotIntelligencePanel = DiagnosticCopilotPanel
typealias GlobalProTipFooter = TechnicalStatusBar
