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
                // Left Navigation Sidebar (220px)
                MayaIntelligenceSidebar(selection: $model.selection)
                    .frame(width: 220)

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
                    .font(.system(size: 13))
                    .foregroundStyle(MayaTheme.textMuted)

                TextField("Ask Maya anything...", text: $model.omnibarQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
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
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .frame(maxWidth: 440)
            .background(MayaTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(MayaTheme.border, lineWidth: 1)
            )

            Spacer()

            // Live Data Status Pill (Top Right)
            HStack(spacing: 6) {
                Circle()
                    .fill(MayaTheme.emerald)
                    .frame(width: 6, height: 6)

                Text(model.connection == .replay ? "Replay Mode" : "Live Data")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(MayaTheme.emerald)

                Image(systemName: "waveform.path")
                    .font(.system(size: 11))
                    .foregroundStyle(MayaTheme.emerald)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(MayaTheme.emerald.opacity(0.12))
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(MayaTheme.emerald.opacity(0.25), lineWidth: 1)
            )
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(MayaTheme.bg)
        .overlay(
            Rectangle()
                .frame(height: 1)
                .foregroundStyle(MayaTheme.border),
            alignment: .bottom
        )
    }
}

// MARK: - Left Navigation Sidebar (220px)

struct MayaIntelligenceSidebar: View {
    @Binding var selection: SidebarItem
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Golden Lotus Brand Header
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    // Golden Stylized Lotus Symbol
                    Image(systemName: "sparkles")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(MayaTheme.goldLotus)

                    Text("Maya")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(MayaTheme.text)
                }

                Text("Drive • Understand • Care")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(MayaTheme.textFaint)
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 16)

            // Navigation Links
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(SidebarItem.allCases) { item in
                        let isSelected = selection == item
                        Button {
                            selection = item
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: item.iconName)
                                    .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
                                    .frame(width: 18, height: 18)
                                    .foregroundStyle(isSelected ? MayaTheme.goldLotus : MayaTheme.textMuted)

                                Text(item.displayLabel)
                                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                                    .foregroundStyle(isSelected ? MayaTheme.text : MayaTheme.textMuted)

                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(isSelected ? MayaTheme.surfaceRaised : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(isSelected ? MayaTheme.borderHighlight : Color.clear, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
            }

            Spacer()

            // Bottom Status Widgets
            VStack(spacing: 8) {
                // Connection Card
                HStack(spacing: 10) {
                    Circle()
                        .fill(MayaTheme.emerald)
                        .frame(width: 8, height: 8)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(model.connection == .replay ? "Replay Simulation" : "Connected")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(MayaTheme.text)

                        Text("OBD-II • Live CAN")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(MayaTheme.textMuted)
                    }

                    Spacer()

                    // Signal bars glyph
                    HStack(alignment: .bottom, spacing: 2) {
                        Rectangle().fill(MayaTheme.emerald).frame(width: 2, height: 4)
                        Rectangle().fill(MayaTheme.emerald).frame(width: 2, height: 7)
                        Rectangle().fill(MayaTheme.emerald).frame(width: 2, height: 10)
                        Rectangle().fill(MayaTheme.emerald).frame(width: 2, height: 13)
                    }
                }
                .padding(10)
                .background(MayaTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(MayaTheme.border, lineWidth: 1)
                )

                // Vehicle Profile Card
                HStack(spacing: 10) {
                    Image(systemName: "car.side.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(MayaTheme.textMuted)

                    VStack(alignment: .leading, spacing: 1) {
                        Text("Skoda Octavia 5E")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(MayaTheme.text)

                        Text("2018 L&K 1.8 TSI")
                            .font(.system(size: 10))
                            .foregroundStyle(MayaTheme.textMuted)
                    }
                    Spacer()
                }
                .padding(10)
                .background(MayaTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(MayaTheme.border, lineWidth: 1)
                )

                // Last sync timestamp
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Last sync")
                            .font(.system(size: 9))
                            .foregroundStyle(MayaTheme.textFaint)
                        Text("Nov 3, 2026 • 9:12 PM")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(MayaTheme.textMuted)
                    }
                    Spacer()
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11))
                        .foregroundStyle(MayaTheme.textMuted)
                }
                .padding(.horizontal, 4)
                .padding(.top, 2)
            }
            .padding(12)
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

// MARK: - Hero Vehicle Greeting Card

struct HeroVehicleGreetingCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Good evening!")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(MayaTheme.text)

                Text("Maya is in great shape.")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(MayaTheme.emerald)

                Text("All systems nominal • Ready for the next journey")
                    .font(.system(size: 13))
                    .foregroundStyle(MayaTheme.textMuted)
                    .padding(.bottom, 6)

                Button {
                    model.selection = .health
                } label: {
                    HStack(spacing: 6) {
                        Text("View Details")
                            .font(.system(size: 13, weight: .semibold))
                        Image(systemName: "arrow.right")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(MayaTheme.surfaceRaised)
                    .foregroundStyle(MayaTheme.text)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(MayaTheme.borderHighlight, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }

            Spacer()

            // Subtle Automotive Silhouette Representation
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(
                        colors: [MayaTheme.surfaceRaised, MayaTheme.surface],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                    .frame(width: 240, height: 110)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(MayaTheme.border, lineWidth: 1)
                    )

                VStack(spacing: 6) {
                    Image(systemName: "car.side.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(MayaTheme.textMuted.opacity(0.85))

                    Text("ŠKODA OCTAVIA 5E L&K")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(MayaTheme.emerald)
                }
            }
        }
        .padding(20)
        .intelligenceCard()
    }
}

// MARK: - Quick Stats KPI Row (4 Cards)

struct QuickStatsKpiRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 12) {
            // Vehicle Health
            KpiCard(
                icon: "heart.fill",
                iconColor: MayaTheme.goldLotus,
                label: "Vehicle Health",
                value: "98%",
                badge: "+1%",
                badgeColor: MayaTheme.emerald,
                progress: 0.98
            )

            // Fuel Economy
            KpiSparklineCard(
                icon: "fuelpump.fill",
                iconColor: MayaTheme.emerald,
                label: "Fuel Economy",
                value: "16.3 km/l",
                badge: "+0.4",
                badgeColor: MayaTheme.emerald
            )

            // Next Service
            KpiServiceCard(
                icon: "wrench.and.screwdriver.fill",
                iconColor: MayaTheme.phosphorCyan,
                label: "Next Service",
                value: "in 12,500 km",
                subtext: "~ 6 months"
            )

            // Odometer
            KpiOdometerCard(
                icon: "gauge.with.needle.fill",
                iconColor: MayaTheme.textMuted,
                label: "Odometer",
                value: "43,713 km",
                badge: "+120",
                badgeColor: MayaTheme.emerald
            )
        }
    }
}

struct KpiCard: View {
    let icon: String
    let iconColor: Color
    let label: String
    let value: String
    let badge: String
    let badgeColor: Color
    let progress: Double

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

            // Progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(MayaTheme.surfaceRaised)
                        .frame(height: 4)
                    Capsule()
                        .fill(MayaTheme.emerald)
                        .frame(width: geo.size.width * progress, height: 4)
                }
            }
            .frame(height: 4)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .intelligenceCard()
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

// MARK: - Car Health Overview Card (With Holographic Subsystems)

struct CarHealthOverviewCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Car Health Overview")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(MayaTheme.text)

                Spacer()

                HStack(spacing: 5) {
                    Circle().fill(MayaTheme.emerald).frame(width: 6, height: 6)
                    Text("Live")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(MayaTheme.emerald)
                }
            }

            HStack(spacing: 20) {
                // Holographic Wireframe Car Graphic with Sensor Nodes
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(MayaTheme.surfaceRaised)
                        .frame(width: 140, height: 110)

                    Image(systemName: "car.fill")
                        .font(.system(size: 54))
                        .foregroundStyle(MayaTheme.emerald.opacity(0.4))

                    // Green sensor nodes
                    Circle().fill(MayaTheme.emerald).frame(width: 6, height: 6).offset(x: -30, y: -10)
                    Circle().fill(MayaTheme.emerald).frame(width: 6, height: 6).offset(x: 20, y: 15)
                    Circle().fill(MayaTheme.emerald).frame(width: 6, height: 6).offset(x: -10, y: -25)
                    Circle().fill(MayaTheme.emerald).frame(width: 6, height: 6).offset(x: 35, y: -10)
                }

                // Subsystem Health Checklist
                VStack(spacing: 6) {
                    SubsystemRow(title: "Engine", status: "Normal", isOk: true)
                    SubsystemRow(title: "Transmission", status: "Normal", isOk: true)
                    SubsystemRow(title: "ABS / ESP", status: "Normal", isOk: true)
                    SubsystemRow(title: "Airbags", status: "Normal", isOk: true)
                    SubsystemRow(title: "Battery", status: "14.1 V", isOk: true)
                }
            }
        }
        .padding(16)
        .intelligenceCard()
    }
}

struct SubsystemRow: View {
    let title: String
    let status: String
    let isOk: Bool

    var body: some View {
        HStack {
            Image(systemName: isOk ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(isOk ? MayaTheme.emerald : MayaTheme.warn)

            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(MayaTheme.text)

            Spacer()

            Text(status)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(isOk ? MayaTheme.emerald : MayaTheme.warn)
        }
    }
}

// MARK: - Performance Trends Card

struct PerformanceTrendsCard: View {
    @State private var selectedRange = "1M"
    let ranges = ["1D", "1W", "1M", "3M", "1Y"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Performance Trends")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(MayaTheme.text)

                Spacer()

                // Range Selector
                HStack(spacing: 2) {
                    ForEach(ranges, id: \.self) { r in
                        Button {
                            selectedRange = r
                        } label: {
                            Text(r)
                                .font(.system(size: 10, weight: selectedRange == r ? .bold : .medium))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(selectedRange == r ? MayaTheme.surfaceHover : Color.clear)
                                .foregroundStyle(selectedRange == r ? MayaTheme.text : MayaTheme.textMuted)
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .background(MayaTheme.surfaceRaised)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }

            // Legend
            HStack(spacing: 14) {
                LegendItem(color: MayaTheme.emerald, label: "Fuel Economy")
                LegendItem(color: MayaTheme.phosphorCyan, label: "Engine Temp")
                LegendItem(color: MayaTheme.coralOrange, label: "Battery Voltage")
            }

            // Waveform Graph Representation
            ZStack(alignment: .leading) {
                // Background grid lines
                VStack(spacing: 16) {
                    Divider().overlay(MayaTheme.border)
                    Divider().overlay(MayaTheme.border)
                    Divider().overlay(MayaTheme.border)
                }

                TrendLine(data: [14, 16, 15, 17, 16, 18, 17, 19, 18])
                    .stroke(MayaTheme.emerald, lineWidth: 2)

                TrendLine(data: [12, 13, 14, 13, 15, 14, 16, 15, 16])
                    .stroke(MayaTheme.phosphorCyan, lineWidth: 2)

                TrendLine(data: [10, 11, 10, 12, 11, 13, 12, 14, 13])
                    .stroke(MayaTheme.coralOrange, lineWidth: 2)
            }
            .frame(height: 70)

            // X-Axis Date markers
            HStack {
                Text("Oct 3").font(.system(size: 9)).foregroundStyle(MayaTheme.textFaint)
                Spacer()
                Text("Oct 10").font(.system(size: 9)).foregroundStyle(MayaTheme.textFaint)
                Spacer()
                Text("Oct 17").font(.system(size: 9)).foregroundStyle(MayaTheme.textFaint)
                Spacer()
                Text("Oct 24").font(.system(size: 9)).foregroundStyle(MayaTheme.textFaint)
                Spacer()
                Text("Oct 31").font(.system(size: 9)).foregroundStyle(MayaTheme.textFaint)
            }
        }
        .padding(16)
        .intelligenceCard()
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

// MARK: - Recent Activity Card

struct RecentActivityCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Recent Activity")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(MayaTheme.text)
                Spacer()
                HStack(spacing: 3) {
                    Text("See all").font(.system(size: 11, weight: .medium))
                    Image(systemName: "arrow.right").font(.system(size: 9))
                }
                .foregroundStyle(MayaTheme.textMuted)
            }

            VStack(alignment: .leading, spacing: 10) {
                ActivityItemRow(icon: "checkmark.circle.fill", iconColor: MayaTheme.emerald, time: "Today, 9:10 PM", text: "Engine performance optimal")
                ActivityItemRow(icon: "car.fill", iconColor: MayaTheme.emerald, time: "Today, 6:32 PM", text: "Short trip completed • 18 km")
                ActivityItemRow(icon: "drop.fill", iconColor: MayaTheme.goldLotus, time: "Yesterday, 8:21 PM", text: "Oil level OK")
                ActivityItemRow(icon: "gauge", iconColor: MayaTheme.goldLotus, time: "Oct 29, 2026", text: "TPMS check passed")
            }
        }
        .padding(16)
        .intelligenceCard()
    }
}

struct ActivityItemRow: View {
    let icon: String
    let iconColor: Color
    let time: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(iconColor)
                .frame(width: 8, height: 8)
                .padding(.top, 4)

            VStack(alignment: .leading, spacing: 2) {
                Text(time)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(MayaTheme.textFaint)

                Text(text)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(MayaTheme.text)
            }
            Spacer()
        }
    }
}

// MARK: - Upcoming Reminders Card

struct UpcomingRemindersCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Upcoming")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(MayaTheme.text)
                Spacer()
                HStack(spacing: 3) {
                    Text("See all").font(.system(size: 11, weight: .medium))
                    Image(systemName: "arrow.right").font(.system(size: 9))
                }
                .foregroundStyle(MayaTheme.textMuted)
            }

            VStack(spacing: 8) {
                UpcomingRow(icon: "wrench.fill", iconColor: MayaTheme.emerald, title: "Service Reminder", subtitle: "in 12,500 km")
                UpcomingRow(icon: "calendar", iconColor: MayaTheme.phosphorCyan, title: "Insurance Renewal", subtitle: "in 3 months")
                UpcomingRow(icon: "exclamationmark.triangle.fill", iconColor: MayaTheme.warn, title: "Check Tyre Pressure", subtitle: "in 1 week")
            }
        }
        .padding(16)
        .intelligenceCard()
    }
}

struct UpcomingRow: View {
    let icon: String
    let iconColor: Color
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundStyle(iconColor)
                .frame(width: 24, height: 24)
                .background(iconColor.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(MayaTheme.text)

            Spacer()

            Text(subtitle)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(iconColor)
        }
        .padding(8)
        .background(MayaTheme.surfaceRaised)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

// MARK: - Right Copilot Intelligence Panel (330px)

struct CopilotIntelligencePanel: View {
    @Environment(AppModel.self) private var model
    @State private var activeTab: String = "assistant"

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            // Header Tabs: AI Assistant | Analysis | Reports
            HStack(spacing: 0) {
                TabButton(title: "AI Assistant", icon: "sparkles", isSelected: activeTab == "assistant") {
                    activeTab = "assistant"
                }
                TabButton(title: "Analysis", icon: nil, isSelected: activeTab == "analysis") {
                    activeTab = "analysis"
                }
                TabButton(title: "Reports", icon: nil, isSelected: activeTab == "reports") {
                    activeTab = "reports"
                }
            }
            .padding(4)
            .background(MayaTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 10)

            Divider().overlay(MayaTheme.border)

            // Scrollable Conversation / Intelligence Stream
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Chat Messages
                    ForEach(model.copilotMessages) { msg in
                        if msg.sender == "user" {
                            HStack {
                                Spacer()
                                Text(msg.text)
                                    .font(.system(size: 12))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(MayaTheme.surfaceHover)
                                    .foregroundStyle(MayaTheme.text)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                        } else {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 12))
                                    .foregroundStyle(MayaTheme.emerald)
                                    .padding(.top, 2)

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(msg.text)
                                        .font(.system(size: 12))
                                        .foregroundStyle(MayaTheme.text)
                                        .lineSpacing(3)
                                }
                                .padding(12)
                                .background(MayaTheme.surface)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(MayaTheme.border, lineWidth: 1)
                                )
                            }
                        }
                    }

                    // Clickable Quick Diagnostic Query Suggestions
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Suggested diagnostic queries")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(MayaTheme.textFaint)

                        SuggestedPromptChip(text: "📈 Why did my fuel economy drop?") {
                            model.sendCopilotQuery("Why did my fuel economy drop?")
                        }
                        SuggestedPromptChip(text: "🔧 Check for issues in the engine") {
                            model.sendCopilotQuery("Check for issues in the engine")
                        }
                        SuggestedPromptChip(text: "📅 Plan my next service") {
                            model.sendCopilotQuery("Plan my next service")
                        }
                        SuggestedPromptChip(text: "🔍 Summarize my recent trips") {
                            model.sendCopilotQuery("Summarize my recent trips")
                        }
                    }
                    .padding(.top, 6)

                    // Insights For You Card
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "lightbulb.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(MayaTheme.goldLotus)
                            Text("Insights for you")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(MayaTheme.text)
                        }

                        Text("Your fuel economy is 3% better than last month. Engine temperature is well within range.")
                            .font(.system(size: 11))
                            .foregroundStyle(MayaTheme.textMuted)
                            .lineSpacing(2)

                        MiniSparklineShape()
                            .stroke(MayaTheme.emerald, lineWidth: 1.5)
                            .frame(height: 12)
                    }
                    .padding(12)
                    .background(MayaTheme.surfaceRaised)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(MayaTheme.border, lineWidth: 1)
                    )
                }
                .padding(14)
            }

            // Bottom Query Input Bar
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    TextField("Ask anything about your car...", text: $model.copilotInputText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(MayaTheme.text)
                        .onSubmit {
                            model.sendCopilotQuery(model.copilotInputText)
                        }

                    Button {
                        model.sendCopilotQuery(model.copilotInputText)
                    } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 20))
                            .foregroundStyle(MayaTheme.emerald)
                    }
                    .buttonStyle(.plain)
                    .disabled(model.copilotInputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(MayaTheme.surfaceRaised)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(MayaTheme.border, lineWidth: 1)
                )

                // Input bar footer badges
                HStack(spacing: 12) {
                    Image(systemName: "paperclip")
                        .font(.system(size: 12))
                        .foregroundStyle(MayaTheme.textMuted)

                    HStack(spacing: 4) {
                        Image(systemName: "car.fill")
                            .font(.system(size: 10))
                        Text("Live Data")
                            .font(.system(size: 10, weight: .medium))
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(MayaTheme.surfaceRaised)
                    .foregroundStyle(MayaTheme.emerald)
                    .clipShape(Capsule())

                    Spacer()

                    Image(systemName: "waveform")
                        .font(.system(size: 12))
                        .foregroundStyle(MayaTheme.textMuted)
                }
            }
            .padding(12)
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
    let icon: String?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 10))
                }
                Text(title)
                    .font(.system(size: 11, weight: isSelected ? .bold : .medium))
            }
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity)
            .background(isSelected ? MayaTheme.surfaceRaised : Color.clear)
            .foregroundStyle(isSelected ? MayaTheme.emerald : MayaTheme.textMuted)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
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
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(MayaTheme.text)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(MayaTheme.surfaceRaised)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(MayaTheme.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Global Pro-Tip Footer Bar

struct GlobalProTipFooter: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "lightbulb.fill")
                .font(.system(size: 11))
                .foregroundStyle(MayaTheme.goldLotus)

            Text("Pro Tip: Keep tyre pressure at 33 PSI for the best mileage and ride comfort.")
                .font(.system(size: 11))
                .foregroundStyle(MayaTheme.textMuted)

            Spacer()

            HStack(spacing: 6) {
                Image(systemName: "leaf.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(MayaTheme.emerald)

                Text("Driving Smart. Living Better.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(MayaTheme.emerald)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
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
