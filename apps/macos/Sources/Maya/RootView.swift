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
                    case .health:
                        EnhancedHealthView()
                    case .liveData:
                        EnhancedLiveDataView()
                    case .faults:
                        EnhancedFaultsView()
                    case .modules:
                        EnhancedModulesView()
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

            // Bottom Section: Compact Key/Value Vehicle Specs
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

                // Cockpit Metrics: Flat grid of 6 tiles, dynamic properties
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

// MARK: - Cockpit Metrics: Flat Grid of Metric Tiles

struct DiagnosticMetricTilesGrid: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
            MetricTile(label: "BATTERY VOLTAGE", value: model.batteryVoltage, status: .ok)
            MetricTile(label: "COOLANT TEMP", value: model.coolantTemp, status: .ok)
            MetricTile(label: "OIL TEMP", value: model.oilTemp, status: .ok)
            MetricTile(label: "CAN RX RATE", value: model.rxRate, status: .info)
            MetricTile(label: "ACTIVE DTCS", value: "\(model.activeDtcs)", status: model.activeDtcs == 0 ? .ok : .warn)
            MetricTile(label: "BUS LOAD", value: model.busLoad, status: .info)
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

// MARK: - Enhanced Health View (Dedicated Subsystem Telemetry Pane)

struct EnhancedHealthView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Section Title
                VStack(alignment: .leading, spacing: 2) {
                    Text("Subsystem Health & Telemetry")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(MayaTheme.text)
                    Text("Live thermal regulation, battery state of health, and transmission mechanicals.")
                        .font(.system(size: 12))
                        .foregroundStyle(MayaTheme.textMuted)
                }

                // Subsystem 1: Battery & Electrical System
                VStack(alignment: .leading, spacing: 8) {
                    Text("BATTERY & ELECTRICAL MANAGEMENT")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(MayaTheme.textMuted)

                    VStack(spacing: 0) {
                        SpecRow(label: "Terminal 30 Voltage", value: model.batteryVoltage)
                        Divider().overlay(MayaTheme.border)
                        SpecRow(label: "Battery State of Health (SoH)", value: "98% (Normal)")
                        Divider().overlay(MayaTheme.border)
                        SpecRow(label: "Resting Voltage (Key Off)", value: "12.65 V")
                        Divider().overlay(MayaTheme.border)
                        SpecRow(label: "Internal Resistance", value: "4.2 mΩ")
                    }
                    .background(MayaTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(MayaTheme.border, lineWidth: 1)
                    )
                }

                // Subsystem 2: Thermal Regulation
                VStack(alignment: .leading, spacing: 8) {
                    Text("THERMAL REGULATION")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(MayaTheme.textMuted)

                    VStack(spacing: 0) {
                        SpecRow(label: "Engine Coolant Temperature", value: model.coolantTemp)
                        Divider().overlay(MayaTheme.border)
                        SpecRow(label: "Engine Oil Temperature", value: model.oilTemp)
                        Divider().overlay(MayaTheme.border)
                        SpecRow(label: "Intake Air Temperature (IAT)", value: "28 °C")
                        Divider().overlay(MayaTheme.border)
                        SpecRow(label: "Radiator Fan Duty Cycle", value: "18% (PWM)")
                    }
                    .background(MayaTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(MayaTheme.border, lineWidth: 1)
                    )
                }

                // Subsystem 3: Transmission Clutches (DQ200 7-Speed)
                VStack(alignment: .leading, spacing: 8) {
                    Text("TRANSMISSION CLUTCH STATUS (DQ200 0CW)")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(MayaTheme.textMuted)

                    VStack(spacing: 0) {
                        SpecRow(label: "Clutch K1 Slip Speed", value: "0 RPM")
                        Divider().overlay(MayaTheme.border)
                        SpecRow(label: "Clutch K2 Slip Speed", value: "0 RPM")
                        Divider().overlay(MayaTheme.border)
                        SpecRow(label: "Mechatronics Hydraulic Pressure", value: "54.2 bar")
                        Divider().overlay(MayaTheme.border)
                        SpecRow(label: "Transmission Fluid Temperature", value: "64 °C")
                    }
                    .background(MayaTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(MayaTheme.border, lineWidth: 1)
                    )
                }
            }
            .padding(16)
        }
        .background(MayaTheme.bg)
    }
}

// MARK: - Enhanced Faults View (Dedicated DTC Scanner & Freeze Frame Pane)

struct EnhancedFaultsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Header
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Diagnostic Trouble Codes (DTCs)")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(MayaTheme.text)
                        Text("ISO 14229 UDS fault memory across engine, transmission, ABS, and gateway ECUs.")
                            .font(.system(size: 12))
                            .foregroundStyle(MayaTheme.textMuted)
                    }

                    Spacer()

                    Text("0 ACTIVE FAULTS")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(MayaTheme.ok)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(MayaTheme.surfaceRaised)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }

                // Status Banner: Zero Active DTCs
                HStack(spacing: 10) {
                    Circle()
                        .fill(MayaTheme.ok)
                        .frame(width: 8, height: 8)

                    Text("All ECUs nominal. Zero active or pending trouble codes detected across J533 Gateway.")
                        .font(.system(size: 12))
                        .foregroundStyle(MayaTheme.text)

                    Spacer()
                }
                .padding(12)
                .background(MayaTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(MayaTheme.border, lineWidth: 1)
                )

                // Historic / Tested DTC Summary Table
                VStack(alignment: .leading, spacing: 8) {
                    Text("ECU FAULT MEMORY AUDIT")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(MayaTheme.textMuted)

                    VStack(spacing: 0) {
                        DtcRow(code: "P0000", module: "01-ENG", desc: "No diagnostic trouble code detected", status: "PASSED")
                        Divider().overlay(MayaTheme.border)
                        DtcRow(code: "U0100", module: "19-GW", desc: "Lost Communication With ECM/PCM", status: "PASSED / TESTED")
                        Divider().overlay(MayaTheme.border)
                        DtcRow(code: "P0299", module: "01-ENG", desc: "Turbocharger Underboost Condition", status: "PASSED / TESTED")
                        Divider().overlay(MayaTheme.border)
                        DtcRow(code: "C102D", module: "03-ABS", desc: "Tire Pressure Monitoring System Status", status: "PASSED / OK")
                    }
                    .background(MayaTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(MayaTheme.border, lineWidth: 1)
                    )
                }

                // Freeze Frame Parameter Inspection
                VStack(alignment: .leading, spacing: 8) {
                    Text("FREEZE-FRAME REFERENCE PARAMETERS")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(MayaTheme.textMuted)

                    VStack(spacing: 0) {
                        SpecRow(label: "Sample Trigger Event", value: "Routine ECU Query (0x22 / UDS)")
                        Divider().overlay(MayaTheme.border)
                        SpecRow(label: "Engine Speed at Capture", value: "1,840 RPM")
                        Divider().overlay(MayaTheme.border)
                        SpecRow(label: "Coolant Temperature", value: "88 °C")
                        Divider().overlay(MayaTheme.border)
                        SpecRow(label: "High Pressure Fuel Rail", value: "140 bar")
                    }
                    .background(MayaTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(MayaTheme.border, lineWidth: 1)
                    )
                }
            }
            .padding(16)
        }
        .background(MayaTheme.bg)
    }
}

struct DtcRow: View {
    let code: String
    let module: String
    let desc: String
    let status: String

    var body: some View {
        HStack(spacing: 8) {
            Text(code)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(MayaTheme.phosphorCyan)
                .frame(width: 50, alignment: .leading)

            Text(module)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(MayaTheme.textMuted)
                .frame(width: 55, alignment: .leading)

            Text(desc)
                .font(.system(size: 12))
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

// MARK: - Enhanced Modules View (Dedicated ECU Gateway & Topology Pane)

struct EnhancedModulesView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Section Title
                VStack(alignment: .leading, spacing: 2) {
                    Text("ECU Gateway Modules")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(MayaTheme.text)
                    Text("MQB controller inventory, part numbers, software revisions, and coding status.")
                        .font(.system(size: 12))
                        .foregroundStyle(MayaTheme.textMuted)
                }

                // Table of Controllers
                VStack(alignment: .leading, spacing: 8) {
                    Text("J533 GATEWAY TOPOLOGY (MQB)")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(MayaTheme.textMuted)

                    VStack(spacing: 0) {
                        ModuleDetailRow(id: "01", name: "Engine (ECM)", hw: "06K 907 425 B", sw: "0004", coding: "011A0012242400081000", status: "OK")
                        Divider().overlay(MayaTheme.border)
                        ModuleDetailRow(id: "02", name: "Transmission (TCM)", hw: "0AM 927 769 E", sw: "6561", coding: "0014", status: "OK")
                        Divider().overlay(MayaTheme.border)
                        ModuleDetailRow(id: "03", name: "Brakes / ABS", hw: "5Q0 614 517 AF", sw: "0333", coding: "1A076B913426", status: "OK")
                        Divider().overlay(MayaTheme.border)
                        ModuleDetailRow(id: "15", name: "Airbags / SRS", hw: "5Q0 959 655 AA", sw: "0012", coding: "980000000000", status: "OK")
                        Divider().overlay(MayaTheme.border)
                        ModuleDetailRow(id: "19", name: "Diagnostic Gateway", hw: "3Q0 907 530 C", sw: "4324", coding: "030100042F08", status: "OK")
                        Divider().overlay(MayaTheme.border)
                        ModuleDetailRow(id: "17", name: "Instrument Cluster", hw: "5G1 920 791 B", sw: "1220", coding: "07A4091823", status: "OK")
                    }
                    .background(MayaTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(MayaTheme.border, lineWidth: 1)
                    )
                }
            }
            .padding(16)
        }
        .background(MayaTheme.bg)
    }
}

struct ModuleDetailRow: View {
    let id: String
    let name: String
    let hw: String
    let sw: String
    let coding: String
    let status: String

    var body: some View {
        HStack(spacing: 8) {
            Text(id)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(MayaTheme.phosphorCyan)
                .frame(width: 22, alignment: .leading)

            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(MayaTheme.text)
                Text("HW: \(hw) · SW: \(sw)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(MayaTheme.textMuted)
            }

            Spacer()

            Text(coding)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(MayaTheme.textFaint)

            Text(status)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(MayaTheme.ok)
        }
        .frame(height: 32)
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

// MARK: - Enhanced Live Data View (With In-Place Filtering & Stream Pause)

struct EnhancedLiveDataView: View {
    @Environment(AppModel.self) private var model

    private var filteredFrames: [FrameRow] {
        model.frames.filter { frame in
            let q = model.liveDataFilterQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let queryMatch = q.isEmpty ||
                frame.arbitrationId.lowercased().contains(q) ||
                frame.dataHex.lowercased().contains(q)
            let dirMatch = model.liveDataDirectionFilter == "ALL" ||
                frame.direction.uppercased() == model.liveDataDirectionFilter
            return queryMatch && dirMatch
        }
    }

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 12) {
            // Header with Buffer Count & Stream State
            HStack {
                Text("Live Data")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(MayaTheme.text)

                Spacer()

                // Pause / Resume Stream Toggle
                Button {
                    model.isStreamPaused.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: model.isStreamPaused ? "play.fill" : "pause.fill")
                            .font(.system(size: 9))
                        Text(model.isStreamPaused ? "Resume" : "Pause")
                            .font(.system(size: 10, weight: .medium))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(MayaTheme.surfaceRaised)
                    .foregroundStyle(MayaTheme.text)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(MayaTheme.borderHighlight, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(model.isStreamPaused ? "Resume frame stream" : "Pause frame stream")

                if !model.frames.isEmpty {
                    Text("\(filteredFrames.count)/\(model.frames.count) BUFFERED")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(MayaTheme.ok)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(MayaTheme.surfaceRaised)
                        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                }
            }

            // Compact In-Place Filter Controls
            HStack(spacing: 10) {
                // Search filter input
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 10))
                        .foregroundStyle(MayaTheme.textMuted)

                    TextField("Filter by Arbitration ID or Hex...", text: $model.liveDataFilterQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(MayaTheme.text)
                        .accessibilityLabel("Filter frames by arbitration ID or hex payload")

                    if !model.liveDataFilterQuery.isEmpty {
                        Button {
                            model.liveDataFilterQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(MayaTheme.textMuted)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(MayaTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(MayaTheme.border, lineWidth: 1)
                )

                // Direction Filter (ALL / RX / TX)
                HStack(spacing: 2) {
                    ForEach(["ALL", "RX", "TX"], id: \.self) { dir in
                        Button {
                            model.liveDataDirectionFilter = dir
                        } label: {
                            Text(dir)
                                .font(.system(size: 9, weight: model.liveDataDirectionFilter == dir ? .bold : .medium, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(model.liveDataDirectionFilter == dir ? MayaTheme.surfaceHover : Color.clear)
                                .foregroundStyle(model.liveDataDirectionFilter == dir ? MayaTheme.text : MayaTheme.textFaint)
                                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Filter by direction \(dir)")
                    }
                }
                .padding(2)
                .background(MayaTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(MayaTheme.border, lineWidth: 1)
                )
            }

            // Table or Empty State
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
            } else if filteredFrames.isEmpty {
                VStack {
                    Spacer()
                    Text("No frames matching filter \"\(model.liveDataFilterQuery)\".")
                        .font(.system(size: 12))
                        .foregroundStyle(MayaTheme.textMuted)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .intelligenceCard()
            } else {
                Table(filteredFrames) {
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

// MARK: - Enhanced Replay Lab View (With Rate Selector & VoiceOver Polish)

struct EnhancedReplayLabView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Replay Lab")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(MayaTheme.text)

                Spacer()

                // Replay Rate Selector
                HStack(spacing: 2) {
                    Text("RATE")
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(MayaTheme.textFaint)
                        .padding(.trailing, 2)

                    ForEach([0.5, 1.0, 2.0], id: \.self) { rate in
                        Button {
                            model.replayRate = rate
                        } label: {
                            Text(String(format: "%.1fx", rate))
                                .font(.system(size: 9, weight: model.replayRate == rate ? .bold : .medium, design: .monospaced))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(model.replayRate == rate ? MayaTheme.surfaceHover : Color.clear)
                                .foregroundStyle(model.replayRate == rate ? MayaTheme.text : MayaTheme.textFaint)
                                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Replay rate \(String(format: "%.1f", rate))x")
                    }
                }
                .padding(2)
                .background(MayaTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(MayaTheme.border, lineWidth: 1)
                )
            }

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
                                .accessibilityLabel("Load \(name) fixture")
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
