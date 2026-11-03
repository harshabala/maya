import MayaKit
import SwiftUI

// MARK: - Root View (Maya Intelligence Cockpit Layout)

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            // Global Omnibar Header (Top Window Bar)
            GlobalOmnibarHeader()

            // Main Three-Column Intelligence Workspace
            HStack(spacing: 0) {
                // Left Navigation Sidebar (200px)
                MayaIntelligenceSidebar(selection: $model.selection)
                    .frame(width: 200)

                // Middle Main Content Area (Fluid)
                Group {
                    switch model.selection {
                    case .overview:
                        HomeIntelligenceView()
                    case .liveData:
                        EnhancedLiveDataView()
                    case .replay:
                        EnhancedReplayLabView()
                    default:
                        VStack(spacing: 12) {
                            Image(systemName: model.selection.iconName)
                                .font(.system(size: 36))
                                .foregroundStyle(MayaTheme.textMuted)
                            Text(model.selection.displayLabel)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(MayaTheme.text)
                            Text("This diagnostic pane is configured for passive read-only observation. No write access permitted.")
                                .font(.system(size: 13))
                                .foregroundStyle(MayaTheme.textMuted)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 400)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(MayaTheme.bg)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Right Copilot Intelligence Panel (330px)
                CopilotIntelligencePanel()
                    .frame(width: 330)
            }

            // Bottom Pro-Tip Footer Bar
            GlobalProTipFooter()
        }
        .background(MayaTheme.bg.ignoresSafeArea())
    }
}

// MARK: - Global Omnibar Header

struct GlobalOmnibarHeader: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 16) {
            // macOS traffic lights padding spacer
            Spacer().frame(width: 60)

            Spacer()

            // Centered Search Omnibar
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(MayaTheme.textMuted)

                TextField("Search telemetry, fault codes, or ask Maya...", text: $model.omnibarQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(MayaTheme.text)
                    .onSubmit {
                        if !model.omnibarQuery.isEmpty {
                            model.sendCopilotQuery(model.omnibarQuery)
                            model.omnibarQuery = ""
                        }
                    }

                HStack(spacing: 2) {
                    Text("⌘")
                    Text("K")
                }
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(MayaTheme.surfaceRaised)
                .foregroundStyle(MayaTheme.textMuted)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: 420)
            .background(MayaTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(MayaTheme.border, lineWidth: 1)
            )

            Spacer()

            // Quiet Status Summary Line (Single Line, dot + plain text)
            HStack(spacing: 8) {
                Circle()
                    .fill(MayaTheme.ok)
                    .frame(width: 6, height: 6)

                Text(model.connection == .replay ? "Replay Mode · 500 kbps" : "CAN Bus Observer · Live")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(MayaTheme.textMuted)

                Text("·")
                    .foregroundStyle(MayaTheme.textFaint)

                Text("TX Disabled")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(MayaTheme.textFaint)
            }
            .padding(.trailing, 16)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(MayaTheme.bg)
        .overlay(
            Rectangle()
                .frame(height: 1)
                .foregroundStyle(MayaTheme.border),
            alignment: .bottom
        )
    }
}

// MARK: - Left Navigation Sidebar (210px)

struct MayaIntelligenceSidebar: View {
    @Binding var selection: SidebarItem
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Brand Header: Lotus Symbol + Technical Subtitle
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(MayaTheme.goldLotus)

                    Text("Maya")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(MayaTheme.text)

                    Spacer()

                    Text("v0.1.0")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(MayaTheme.textFaint)
                }

                Text("MQB Chassis 5E · Observer")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(MayaTheme.textFaint)
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 12)

            Divider().overlay(MayaTheme.border)

            // Navigation Links: 28px row height, 2px left active marker
            ScrollView {
                VStack(spacing: 1) {
                    ForEach(SidebarItem.allCases) { item in
                        let isSelected = selection == item
                        Button {
                            selection = item
                        } label: {
                            HStack(spacing: 10) {
                                // 2px left marker in active state
                                Rectangle()
                                    .fill(isSelected ? MayaTheme.primaryAccent : Color.clear)
                                    .frame(width: 2, height: 14)

                                Image(systemName: item.iconName)
                                    .font(.system(size: 13))
                                    .frame(width: 16, height: 16)
                                    .foregroundStyle(isSelected ? MayaTheme.primaryAccent : MayaTheme.textMuted)

                                Text(item.displayLabel)
                                    .font(.system(size: 12, weight: isSelected ? .medium : .regular))
                                    .foregroundStyle(isSelected ? MayaTheme.text : MayaTheme.textMuted)

                                Spacer()
                            }
                            .frame(height: 28)
                            .padding(.trailing, 10)
                            .background(isSelected ? MayaTheme.surfaceRaised.opacity(0.6) : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 8)
            }

            Spacer()

            // Bottom Vehicle Spec Key/Value Table (Compact, 2 columns, labels in text-muted, values in mono)
            VStack(spacing: 4) {
                Divider().overlay(MayaTheme.border).padding(.bottom, 6)

                VStack(spacing: 5) {
                    SidebarSpecRow(label: "VEHICLE", value: "Octavia 5E")
                    SidebarSpecRow(label: "ENGINE", value: "1.8 TSI CJSA")
                    SidebarSpecRow(label: "LINK", value: model.connection == .replay ? "REPLAY 500K" : "OBD-II LIVE")
                    SidebarSpecRow(label: "POLICY", value: "TRIPWIRE-RO")
                    SidebarSpecRow(label: "BUFF", value: "\(model.frames.count) FRAMES")
                }
                .padding(8)
                .background(MayaTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(MayaTheme.border, lineWidth: 1)
                )

                // Last sync timestamp
                HStack {
                    Text("SYNC")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(MayaTheme.textFaint)
                    Spacer()
                    Text("mqb-idle.jsonl")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(MayaTheme.textMuted)
                }
                .padding(.horizontal, 6)
                .padding(.top, 2)
            }
            .padding(10)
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

struct SidebarSpecRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(MayaTheme.textMuted)
            Spacer()
            Text(value)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(MayaTheme.text)
        }
    }
}

// MARK: - Home Intelligence Main View

struct HomeIntelligenceView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Top Hero Banner Card
                HeroVehicleGreetingCard()

                // Quick Stats KPI 4-Card Row
                QuickStatsKpiRow()

                // Main 2-Column Section: Car Health & Performance vs Activity & Upcoming
                HStack(alignment: .top, spacing: 16) {
                    // Left Diagnostic Column
                    VStack(spacing: 16) {
                        CarHealthOverviewCard()
                        PerformanceTrendsCard()
                    }
                    .frame(maxWidth: .infinity)

                    // Right Activity & Service Column
                    VStack(spacing: 16) {
                        RecentActivityCard()
                        UpcomingRemindersCard()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(18)
        }
        .background(MayaTheme.bg)
    }
}

// MARK: - Vehicle Readiness Header Strip (Calm, Dense, Diagnostic-First)

struct HeroVehicleGreetingCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text("Škoda Octavia 5E · 1.8 TSI CJSA")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(MayaTheme.text)

                    Text("MQB-A")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(MayaTheme.surfaceRaised)
                        .foregroundStyle(MayaTheme.textMuted)
                        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                }

                Text("Hardware tripwire armed · Passive CAN observer active · 0 active DTCs across 24 controllers")
                    .font(.system(size: 11))
                    .foregroundStyle(MayaTheme.textMuted)
            }

            Spacer()

            // Telemetry Status Chips
            HStack(spacing: 8) {
                TelemetryPill(label: "BUS", value: "500 KBPS")
                TelemetryPill(label: "MODE", value: "OBSERVER")
                TelemetryPill(label: "TX", value: "TRIPWIRE-OFF", isWarning: true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(MayaTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(MayaTheme.border, lineWidth: 1)
        )
    }
}

struct TelemetryPill: View {
    let label: String
    let value: String
    var isWarning: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(MayaTheme.textFaint)
            Text(value)
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundStyle(isWarning ? MayaTheme.warn : MayaTheme.ok)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(MayaTheme.surfaceRaised)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(MayaTheme.border, lineWidth: 1)
        )
    }
}

// MARK: - Quick Stats KPI Row (4 Flat Diagnostic Metric Tiles)

struct QuickStatsKpiRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 10) {
            FlatMetricTile(
                label: "HEALTH INDEX",
                value: "98.2%",
                delta: "+0.4%",
                subtext: "All ECUs nominal"
            )

            FlatMetricTile(
                label: "AVG CONSUMPTION",
                value: "16.3 km/l",
                delta: "+0.4 km/l",
                subtext: "Idle baseline nominal"
            )

            FlatMetricTile(
                label: "NEXT SERVICE",
                value: "12,500 km",
                delta: "~6 mo",
                subtext: "Inspection schedule"
            )

            FlatMetricTile(
                label: "ODOMETER",
                value: "43,713 km",
                delta: "+18 km",
                subtext: "Verified via Gateway"
            )
        }
    }
}

struct FlatMetricTile: View {
    let label: String
    let value: String
    let delta: String
    let subtext: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(MayaTheme.textMuted)
                Spacer()
                Text(delta)
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(MayaTheme.ok)
            }

            Text(value)
                .font(.system(size: 17, weight: .semibold, design: .monospaced))
                .foregroundStyle(MayaTheme.text)
                .padding(.vertical, 1)

            Text(subtext)
                .font(.system(size: 10))
                .foregroundStyle(MayaTheme.textFaint)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MayaTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(MayaTheme.border, lineWidth: 1)
        )
    }
}

struct KpiSparklineCard: View {
    let icon: String
    let iconColor: Color
    let label: String
    let value: String
    let badge: String
    let badgeColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundStyle(iconColor)
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(MayaTheme.textMuted)
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(MayaTheme.text)

                Text(badge)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(badgeColor)
            }

            // Mini sparkline curve
            MiniSparklineShape()
                .stroke(MayaTheme.emerald, lineWidth: 1.5)
                .frame(height: 12)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .intelligenceCard()
    }
}

struct KpiServiceCard: View {
    let icon: String
    let iconColor: Color
    let label: String
    let value: String
    let subtext: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundStyle(iconColor)
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(MayaTheme.textMuted)
            }

            Text(value)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(MayaTheme.text)

            Text(subtext)
                .font(.system(size: 11))
                .foregroundStyle(MayaTheme.textMuted)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .intelligenceCard()
    }
}

struct KpiOdometerCard: View {
    let icon: String
    let iconColor: Color
    let label: String
    let value: String
    let badge: String
    let badgeColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundStyle(iconColor)
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(MayaTheme.textMuted)
            }

            Text(value)
                .font(.system(size: 18, weight: .bold, design: .monospaced))
                .foregroundStyle(MayaTheme.text)

            HStack(spacing: 3) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 8, weight: .bold))
                Text(badge)
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(badgeColor)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .intelligenceCard()
    }
}

struct MiniSparklineShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let points: [CGFloat] = [0.8, 0.4, 0.7, 0.3, 0.5, 0.2, 0.6, 0.1, 0.4]
        let step = rect.width / CGFloat(points.count - 1)
        for (i, p) in points.enumerated() {
            let x = CGFloat(i) * step
            let y = rect.height * p
            if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        return path
    }
}

// MARK: - Subsystem Architecture & Controller Matrix (Technical, High-Craft)

struct CarHealthOverviewCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Subsystem Controller Topology")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MayaTheme.text)

                Spacer()

                HStack(spacing: 5) {
                    Circle().fill(MayaTheme.ok).frame(width: 5, height: 5)
                    Text("500 kbps CAN")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(MayaTheme.textMuted)
                }
            }

            HStack(spacing: 16) {
                // Technical Chassis Schematic Outline with Labeled Nodes
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(MayaTheme.surfaceRaised)
                        .frame(width: 130, height: 130)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(MayaTheme.border, lineWidth: 1)
                        )

                    // Minimal Chassis Skeleton
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(MayaTheme.borderHighlight, lineWidth: 1)
                        .frame(width: 56, height: 100)

                    // Axle hairlines
                    Rectangle()
                        .fill(MayaTheme.borderHighlight)
                        .frame(width: 76, height: 1)
                        .offset(y: -30)

                    Rectangle()
                        .fill(MayaTheme.borderHighlight)
                        .frame(width: 76, height: 1)
                        .offset(y: 30)

                    // ECU Nodes
                    SchematicNode(label: "ENG", id: "01", x: 0, y: -30)
                    SchematicNode(label: "DSG", id: "02", x: 14, y: -10)
                    SchematicNode(label: "ABS", id: "03", x: -16, y: -10)
                    SchematicNode(label: "GW", id: "19", x: 0, y: 5)
                    SchematicNode(label: "SRS", id: "15", x: 0, y: 25)
                }

                // Subsystem Controller Rows (Monospace, 26px height, hover state)
                VStack(spacing: 2) {
                    SubsystemRow(code: "01", title: "Engine (CJSA)", status: "Normal", isOk: true)
                    SubsystemRow(code: "02", title: "Transmission (DQ200)", status: "Normal", isOk: true)
                    SubsystemRow(code: "03", title: "Brakes (MK100 ESC)", status: "Normal", isOk: true)
                    SubsystemRow(code: "15", title: "Airbags (Restraints)", status: "Armed", isOk: true)
                    SubsystemRow(code: "19", title: "Gateway (5Q0)", status: "14.1 V", isOk: true)
                }
            }
        }
        .padding(14)
        .background(MayaTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(MayaTheme.border, lineWidth: 1)
        )
    }
}

struct SchematicNode: View {
    let label: String
    let id: String
    let x: CGFloat
    let y: CGFloat

    var body: some View {
        HStack(spacing: 2) {
            Circle()
                .fill(MayaTheme.ok)
                .frame(width: 4, height: 4)
            Text(label)
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundStyle(MayaTheme.text)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .background(MayaTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .stroke(MayaTheme.borderHighlight, lineWidth: 0.5)
        )
        .offset(x: x, y: y)
    }
}

struct SubsystemRow: View {
    let code: String
    let title: String
    let status: String
    let isOk: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text(code)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(MayaTheme.textFaint)
                .frame(width: 18, alignment: .leading)

            Circle()
                .fill(isOk ? MayaTheme.ok : MayaTheme.warn)
                .frame(width: 5, height: 5)

            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(MayaTheme.text)

            Spacer()

            Text(status)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(isOk ? MayaTheme.ok : MayaTheme.warn)
        }
        .frame(height: 24)
        .padding(.horizontal, 6)
        .background(Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}

// MARK: - Performance Trends Card (Precision Hairline Telemetry)

struct PerformanceTrendsCard: View {
    @State private var selectedRange = "1M"
    let ranges = ["1D", "1W", "1M", "3M", "1Y"]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Diagnostic Telemetry Trends")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MayaTheme.text)

                Spacer()

                // Range Selector (Subtle text buttons)
                HStack(spacing: 1) {
                    ForEach(ranges, id: \.self) { r in
                        Button {
                            selectedRange = r
                        } label: {
                            Text(r)
                                .font(.system(size: 10, weight: selectedRange == r ? .bold : .medium, design: .monospaced))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(selectedRange == r ? MayaTheme.surfaceHover : Color.clear)
                                .foregroundStyle(selectedRange == r ? MayaTheme.text : MayaTheme.textFaint)
                                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .background(MayaTheme.surfaceRaised)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }

            // Legend
            HStack(spacing: 14) {
                LegendItem(color: MayaTheme.ok, label: "Consumption (km/l)")
                LegendItem(color: MayaTheme.phosphorCyan, label: "Coolant Temp (°C)")
                LegendItem(color: MayaTheme.coralOrange, label: "Battery (V)")
            }

            // Hairline Graph Representation
            ZStack(alignment: .leading) {
                VStack(spacing: 16) {
                    Divider().overlay(MayaTheme.border)
                    Divider().overlay(MayaTheme.border)
                    Divider().overlay(MayaTheme.border)
                }

                TrendLine(data: [14, 16, 15, 17, 16, 18, 17, 19, 18])
                    .stroke(MayaTheme.ok, lineWidth: 1.5)

                TrendLine(data: [12, 13, 14, 13, 15, 14, 16, 15, 16])
                    .stroke(MayaTheme.phosphorCyan, lineWidth: 1.5)

                TrendLine(data: [10, 11, 10, 12, 11, 13, 12, 14, 13])
                    .stroke(MayaTheme.coralOrange, lineWidth: 1.5)
            }
            .frame(height: 65)

            // X-Axis Date markers
            HStack {
                Text("Oct 3").font(.system(size: 9, design: .monospaced)).foregroundStyle(MayaTheme.textFaint)
                Spacer()
                Text("Oct 10").font(.system(size: 9, design: .monospaced)).foregroundStyle(MayaTheme.textFaint)
                Spacer()
                Text("Oct 17").font(.system(size: 9, design: .monospaced)).foregroundStyle(MayaTheme.textFaint)
                Spacer()
                Text("Oct 24").font(.system(size: 9, design: .monospaced)).foregroundStyle(MayaTheme.textFaint)
                Spacer()
                Text("Oct 31").font(.system(size: 9, design: .monospaced)).foregroundStyle(MayaTheme.textFaint)
            }
        }
        .padding(14)
        .background(MayaTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(MayaTheme.border, lineWidth: 1)
        )
    }
}

struct LegendItem: View {
    let color: Color
    let label: String

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(MayaTheme.textMuted)
        }
    }
}

struct TrendLine: Shape {
    let data: [CGFloat]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard data.count > 1 else { return path }
        let step = rect.width / CGFloat(data.count - 1)
        let minVal: CGFloat = 8
        let maxVal: CGFloat = 22
        let range = maxVal - minVal

        for (i, v) in data.enumerated() {
            let x = CGFloat(i) * step
            let y = rect.height - ((v - minVal) / range * rect.height)
            if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        return path
    }
}

// MARK: - Recent Activity Card (Diagnostic Event Stream)

struct RecentActivityCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Diagnostic Event Stream")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MayaTheme.text)
                Spacer()
                Text("LIVE")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(MayaTheme.ok)
            }

            VStack(alignment: .leading, spacing: 6) {
                ActivityItemRow(iconColor: MayaTheme.ok, time: "21:10:04", text: "0x01 Engine ECU nominal · 760 RPM idle")
                ActivityItemRow(iconColor: MayaTheme.ok, time: "18:32:15", text: "Short drive recorded · 18 km · Avg 16.3 km/l")
                ActivityItemRow(iconColor: MayaTheme.info, time: "12:04:11", text: "Oil level & pressure within factory tolerance")
                ActivityItemRow(iconColor: MayaTheme.info, time: "Oct 29", text: "TPMS tire pressure baseline re-verified")
            }
        }
        .padding(14)
        .background(MayaTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(MayaTheme.border, lineWidth: 1)
        )
    }
}

struct ActivityItemRow: View {
    let iconColor: Color
    let time: String
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle()
                .fill(iconColor)
                .frame(width: 5, height: 5)
                .padding(.top, 2)

            Text(time)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(MayaTheme.textFaint)
                .frame(width: 52, alignment: .leading)

            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(MayaTheme.text)
                .lineLimit(1)

            Spacer()
        }
        .frame(height: 22)
    }
}

// MARK: - Upcoming Maintenance Card

struct UpcomingRemindersCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Maintenance Schedule")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MayaTheme.text)
                Spacer()
                Text("MQB 15K INTERVAL")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(MayaTheme.textFaint)
            }

            VStack(spacing: 5) {
                UpcomingRow(title: "Engine Oil & Filter Service", countdown: "in 12,500 km", isDueSoon: false)
                UpcomingRow(title: "DQ200 DSG Mechatronic Inspection", countdown: "in 3 months", isDueSoon: false)
                UpcomingRow(title: "Tire Rotation & Cold Pressure Audit", countdown: "in 1 week", isDueSoon: true)
            }
        }
        .padding(14)
        .background(MayaTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(MayaTheme.border, lineWidth: 1)
        )
    }
}

struct UpcomingRow: View {
    let title: String
    let countdown: String
    let isDueSoon: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(MayaTheme.text)

            Spacer()

            Text(countdown)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(isDueSoon ? MayaTheme.warn : MayaTheme.textMuted)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(MayaTheme.surfaceRaised)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}

// MARK: - Right Copilot Intelligence Panel (320px)

struct CopilotIntelligencePanel: View {
    @Environment(AppModel.self) private var model
    @State private var activeTab: String = "assistant"

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            // Header Tabs: Copilot | Telemetry Analysis | Reports
            HStack(spacing: 0) {
                TabButton(title: "Copilot", isSelected: activeTab == "assistant") {
                    activeTab = "assistant"
                }
                TabButton(title: "Analysis", isSelected: activeTab == "analysis") {
                    activeTab = "analysis"
                }
                TabButton(title: "Reports", isSelected: activeTab == "reports") {
                    activeTab = "reports"
                }
            }
            .padding(3)
            .background(MayaTheme.surfaceRaised)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 8)

            Divider().overlay(MayaTheme.border)

            // Scrollable Conversation / Intelligence Stream
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    // Chat Messages
                    ForEach(model.copilotMessages) { msg in
                        if msg.sender == "user" {
                            HStack {
                                Spacer()
                                Text(msg.text)
                                    .font(.system(size: 11))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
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
                                    Text("MAYA COPILOT")
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .foregroundStyle(MayaTheme.textMuted)
                                    Spacer()
                                    Text("READ-ONLY")
                                        .font(.system(size: 8, design: .monospaced))
                                        .foregroundStyle(MayaTheme.textFaint)
                                }

                                Text(msg.text)
                                    .font(.system(size: 11))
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

                    // Clickable Diagnostic Prompt Recommendations
                    VStack(alignment: .leading, spacing: 4) {
                        Text("DIAGNOSTIC QUERIES")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(MayaTheme.textFaint)
                            .padding(.top, 4)

                        SuggestedPromptChip(text: "Why did fuel economy improve during idle?") {
                            model.sendCopilotQuery("Why did fuel economy improve during idle?")
                        }
                        SuggestedPromptChip(text: "Inspect CAN bus error passive counters") {
                            model.sendCopilotQuery("Inspect CAN bus error passive counters")
                        }
                        SuggestedPromptChip(text: "Check DQ200 DSG clutch slip telemetry") {
                            model.sendCopilotQuery("Check DQ200 DSG clutch slip telemetry")
                        }
                        SuggestedPromptChip(text: "Audit diagnostic freeze frames") {
                            model.sendCopilotQuery("Audit diagnostic freeze frames")
                        }
                    }

                    // Predictive Telemetry Insight Card
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Circle().fill(MayaTheme.ok).frame(width: 5, height: 5)
                            Text("TELEMETRY INSIGHT")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(MayaTheme.textMuted)
                        }

                        Text("Fuel economy +3% vs baseline. Coolant temperature stable at 90°C. 0 pending DTCs across 24 controllers.")
                            .font(.system(size: 11))
                            .foregroundStyle(MayaTheme.textMuted)
                            .lineSpacing(2)

                        MiniSparklineShape()
                            .stroke(MayaTheme.ok, lineWidth: 1.5)
                            .frame(height: 10)
                    }
                    .padding(10)
                    .background(MayaTheme.surfaceRaised)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(MayaTheme.border, lineWidth: 1)
                    )
                }
                .padding(12)
            }

            // Bottom Query Input Bar
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    TextField("Ask anything about vehicle telemetry...", text: $model.copilotInputText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundStyle(MayaTheme.text)
                        .onSubmit {
                            model.sendCopilotQuery(model.copilotInputText)
                        }

                    Button {
                        model.sendCopilotQuery(model.copilotInputText)
                    } label: {
                        Text("Send")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(MayaTheme.primaryAccent)
                            .foregroundStyle(MayaTheme.bg)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(model.copilotInputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(MayaTheme.surfaceRaised)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(MayaTheme.border, lineWidth: 1)
                )

                // Input bar status line
                HStack(spacing: 8) {
                    HStack(spacing: 4) {
                        Circle().fill(MayaTheme.ok).frame(width: 4, height: 4)
                        Text("mqb-idle fixture")
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(MayaTheme.textFaint)
                    }

                    Spacer()

                    Text("Zero Transmit Tripwire Active")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(MayaTheme.textFaint)
                }
                .padding(.horizontal, 2)
            }
            .padding(10)
            .background(MayaTheme.surface)
            .overlay(
                Rectangle()
                    .frame(height: 1)
                    .foregroundStyle(MayaTheme.border),
                alignment: .top
            )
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

struct TabButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity)
                .background(isSelected ? MayaTheme.surface : Color.clear)
                .foregroundStyle(isSelected ? MayaTheme.primaryAccent : MayaTheme.textMuted)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct SuggestedPromptChip: View {
    let text: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(text)
                    .font(.system(size: 11))
                    .foregroundStyle(MayaTheme.textMuted)
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(MayaTheme.surfaceRaised)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(MayaTheme.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Global Pro-Tip Footer Bar (Technical Status Ticker)

struct GlobalProTipFooter: View {
    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(MayaTheme.ok)
                .frame(width: 5, height: 5)

            Text("SAFETY TRIPWIRE: Compile-time passive observer · Bus write methods inhibited · Non-executable AI proposals")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(MayaTheme.textMuted)

            Spacer()

            Text("MQB DBC v2.1 · ŠKODA OCTAVIA 5E 1.8 TSI CJSA")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(MayaTheme.textFaint)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(MayaTheme.surfaceRaised)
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
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(MayaTheme.text)

                Spacer()

                if !model.frames.isEmpty {
                    Text("\(model.frames.count) BUFFERED")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(MayaTheme.emerald)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(MayaTheme.emerald.opacity(0.12))
                        .clipShape(Capsule())
                }
            }

            if model.frames.isEmpty {
                VStack {
                    Spacer()
                    Text("No frames. Load a fixture in Replay Lab or start capture.")
                        .font(.system(size: 13))
                        .foregroundStyle(MayaTheme.textMuted)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .intelligenceCard()
            } else {
                Table(model.frames) {
                    TableColumn("ID") { row in
                        Text(row.arbitrationId)
                            .font(.system(.body, design: .monospaced).bold())
                            .foregroundStyle(MayaTheme.phosphorCyan)
                    }
                    .width(min: 80, ideal: 100)

                    TableColumn("DLC") { row in
                        Text("\(row.dlc)")
                            .font(.system(.body, design: .monospaced))
                            .foregroundStyle(MayaTheme.textMuted)
                    }
                    .width(min: 40, ideal: 50)

                    TableColumn("Data") { row in
                        Text(formatHexPayload(row.dataHex))
                            .font(.system(.body, design: .monospaced))
                            .foregroundStyle(MayaTheme.text)
                    }
                    .width(min: 160, ideal: 220)

                    TableColumn("Dir") { row in
                        Text(row.direction.uppercased())
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(MayaTheme.emerald)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(MayaTheme.emerald.opacity(0.15))
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                    .width(min: 50, ideal: 60)
                }
            }
        }
        .padding(18)
        .background(MayaTheme.bg)
    }
}

// MARK: - Replay Lab View

struct EnhancedReplayLabView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Replay Lab")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(MayaTheme.text)

            VStack(alignment: .leading, spacing: 10) {
                Text("Fixtures")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(MayaTheme.textMuted)

                if model.fixtures.isEmpty {
                    Text("No fixtures found.")
                        .font(.system(size: 13))
                        .foregroundStyle(MayaTheme.textMuted)
                        .padding(12)
                } else {
                    VStack(spacing: 0) {
                        ForEach(model.fixtures, id: \.self) { path in
                            let name = URL(fileURLWithPath: path).lastPathComponent
                            HStack {
                                Text(name)
                                    .font(.system(size: 13, design: .monospaced))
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
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)

                            if path != model.fixtures.last {
                                Divider().overlay(MayaTheme.border)
                            }
                        }
                    }
                    .intelligenceCard()
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Recorded Sessions")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(MayaTheme.textMuted)

                if model.sessions.isEmpty {
                    Text("No sessions recorded yet.")
                        .font(.system(size: 13))
                        .foregroundStyle(MayaTheme.textMuted)
                        .padding(12)
                } else {
                    VStack(spacing: 0) {
                        ForEach(model.sessions) { s in
                            HStack {
                                Text(s.startedAt)
                                    .font(.system(size: 13, design: .monospaced))
                                    .foregroundStyle(MayaTheme.text)
                                Spacer()
                                Text("\(s.sourceKind) • \(s.frameCount) frames • RX only")
                                    .font(.system(size: 12))
                                    .foregroundStyle(MayaTheme.textMuted)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)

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
        .padding(18)
        .background(MayaTheme.bg)
    }
}

// MARK: - Compatibility Typealiases

typealias OverviewView = HomeIntelligenceView
typealias LiveDataView = EnhancedLiveDataView
typealias ReplayLabView = EnhancedReplayLabView
typealias EnhancedOverviewView = HomeIntelligenceView
