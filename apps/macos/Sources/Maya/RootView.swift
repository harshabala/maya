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
                // Left Navigation Sidebar (210px)
                MayaIntelligenceSidebar(selection: $model.selection)
                    .frame(width: 210)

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
                            Text("Passive read-only observation mode. Bus write methods are disabled by compile-time tripwire.")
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

                // Right Copilot Intelligence Panel (340px)
                CopilotIntelligencePanel()
                    .frame(width: 340)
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
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 16) {
            // macOS traffic lights padding spacer
            Spacer().frame(width: 68)

            Spacer()

            // Centered Search Omnibar
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(MayaTheme.textMuted)

                TextField("Ask Maya anything...", text: $model.omnibarQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(MayaTheme.text)
                    .focused($isSearchFocused)
                    .accessibilityLabel("Search telemetry, DTCs, or ask Maya")
                    .onSubmit {
                        if !model.omnibarQuery.isEmpty {
                            model.sendCopilotQuery(model.omnibarQuery)
                            model.omnibarQuery = ""
                        }
                    }

                Button {
                    isSearchFocused = true
                } label: {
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
                .buttonStyle(.plain)
                .keyboardShortcut("k", modifiers: .command)
                .accessibilityLabel("Focus search command bar")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .frame(maxWidth: 440)
            .background(MayaTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isSearchFocused ? MayaTheme.borderHighlight : MayaTheme.border, lineWidth: 1)
            )

            Spacer()

            // Live Data Status Pill
            HStack(spacing: 6) {
                Circle()
                    .fill(model.ipcState == .connected ? MayaTheme.ok : MayaTheme.fault)
                    .frame(width: 6, height: 6)

                Text(model.ipcState == .connected ? "Live Data" : "Offline")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(model.ipcState == .connected ? MayaTheme.ok : MayaTheme.fault)

                Image(systemName: "waveform.path")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(model.ipcState == .connected ? MayaTheme.ok : MayaTheme.textFaint)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(MayaTheme.surfaceRaised.opacity(0.8))
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(MayaTheme.border, lineWidth: 1)
            )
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

// MARK: - Lotus Logo Shape (Golden Brand Blossom)

struct LotusLogoShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        let cx = rect.midX
        let base = rect.maxY - h * 0.12

        // Center primary upright petal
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

        // Outer left petal
        path.move(to: CGPoint(x: cx, y: base))
        path.addQuadCurve(to: CGPoint(x: cx - w * 0.45, y: rect.minY + h * 0.48), control: CGPoint(x: cx - w * 0.48, y: base - h * 0.20))
        path.addQuadCurve(to: CGPoint(x: cx, y: base), control: CGPoint(x: cx - w * 0.20, y: base - h * 0.15))

        // Outer right petal
        path.move(to: CGPoint(x: cx, y: base))
        path.addQuadCurve(to: CGPoint(x: cx + w * 0.45, y: rect.minY + h * 0.48), control: CGPoint(x: cx + w * 0.20, y: base - h * 0.15))
        path.addQuadCurve(to: CGPoint(x: cx, y: base), control: CGPoint(x: cx + w * 0.48, y: base - h * 0.20))

        return path
    }
}

// MARK: - Left Navigation Sidebar (210px)

struct MayaIntelligenceSidebar: View {
    @Binding var selection: SidebarItem
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Brand Header: Lotus Symbol + Slogan
            VStack(alignment: .center, spacing: 6) {
                LotusLogoShape()
                    .stroke(MayaTheme.goldLotus, lineWidth: 1.4)
                    .frame(width: 32, height: 26)
                    .padding(.top, 6)

                Text("Maya")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(MayaTheme.text)

                Text("Drive • Understand • Care")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(MayaTheme.textMuted)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 16)

            Divider().overlay(MayaTheme.border)

            // Navigation Links
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(SidebarItem.allCases) { item in
                        let isSelected = selection == item
                        Button {
                            selection = item
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: item.iconName)
                                    .font(.system(size: 13))
                                    .frame(width: 18, height: 18)
                                    .foregroundStyle(isSelected ? MayaTheme.goldLotus : MayaTheme.textMuted)

                                Text(item.displayLabel)
                                    .font(.system(size: 12, weight: isSelected ? .medium : .regular))
                                    .foregroundStyle(isSelected ? MayaTheme.text : MayaTheme.textMuted)

                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .frame(height: 32)
                            .background(isSelected ? MayaTheme.surfaceRaised : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(isSelected ? MayaTheme.borderHighlight : Color.clear, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 10)
            }

            Spacer()

            // Bottom Section: Connection Card, Vehicle Identity Card, and Sync Ticker
            VStack(spacing: 8) {
                Divider().overlay(MayaTheme.border).padding(.bottom, 2)

                // 1. Connection status card
                HStack(spacing: 8) {
                    Circle()
                        .fill(model.ipcState == .connected ? MayaTheme.ok : MayaTheme.fault)
                        .frame(width: 6, height: 6)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(model.ipcState == .connected ? "Connected" : "Disconnected")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(MayaTheme.text)
                        Text(model.connection == .replay ? "Replay · Live" : "OBD-II · Live")
                            .font(.system(size: 9))
                            .foregroundStyle(MayaTheme.textMuted)
                    }

                    Spacer()

                    // Signal strength bars
                    HStack(alignment: .bottom, spacing: 2) {
                        RoundedRectangle(cornerRadius: 1).fill(MayaTheme.ok).frame(width: 2.5, height: 4)
                        RoundedRectangle(cornerRadius: 1).fill(MayaTheme.ok).frame(width: 2.5, height: 7)
                        RoundedRectangle(cornerRadius: 1).fill(MayaTheme.ok).frame(width: 2.5, height: 11)
                    }
                }
                .padding(10)
                .background(MayaTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(MayaTheme.border, lineWidth: 1)
                )

                // 2. Vehicle spec card
                HStack(spacing: 10) {
                    Image(systemName: "car.side.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(MayaTheme.textMuted)

                    VStack(alignment: .leading, spacing: 1) {
                        Text("Skoda Octavia 5E")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(MayaTheme.text)
                        Text("2018 L&K 1.8 TSI")
                            .font(.system(size: 9))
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

                // 3. Last sync timestamp & refresh
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Last sync")
                            .font(.system(size: 9))
                            .foregroundStyle(MayaTheme.textFaint)
                        Text("Nov 1, 2026 • 9:12 PM")
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(MayaTheme.textMuted)
                    }
                    Spacer()
                    Button {
                        // Refresh action
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10))
                            .foregroundStyle(MayaTheme.textMuted)
                            .padding(5)
                            .background(MayaTheme.surfaceRaised)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Refresh telemetry synchronization")
                }
                .padding(.horizontal, 4)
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

// MARK: - Home Intelligence Main View

struct HomeIntelligenceView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Top Hero Banner Card
                HeroVehicleGreetingCard()

                // Quick Stats KPI 4-Card Row
                QuickStatsKpiRow()

                // Main 2-Column Section: Car Health & Performance vs Activity & Upcoming
                HStack(alignment: .top, spacing: 14) {
                    // Left Column
                    VStack(spacing: 14) {
                        CarHealthOverviewCard()
                        PerformanceTrendsCard()
                    }
                    .frame(maxWidth: .infinity)

                    // Right Column
                    VStack(spacing: 14) {
                        RecentActivityCard()
                        UpcomingRemindersCard()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(16)
        }
        .background(MayaTheme.bg)
    }
}

// MARK: - Hero Vehicle Greeting Card (Subtle, Calm Intelligence Layer)

struct HeroVehicleGreetingCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            // Left Content
            VStack(alignment: .leading, spacing: 6) {
                Text("Good evening")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(MayaTheme.text)

                Text("Maya is in great shape.")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(MayaTheme.ok)

                Text("All systems nominal • Ready for the next journey")
                    .font(.system(size: 12))
                    .foregroundStyle(MayaTheme.textMuted)

                Button {
                    model.selection = .health
                } label: {
                    HStack(spacing: 5) {
                        Text("View Details")
                            .font(.system(size: 11, weight: .medium))
                        Image(systemName: "arrow.right")
                            .font(.system(size: 9))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(MayaTheme.surfaceRaised)
                    .foregroundStyle(MayaTheme.text)
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .stroke(MayaTheme.borderHighlight, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }

            Spacer()

            // Right: Subtle Architectural Vehicle Graphic
            OctaviaContourGraphic()
                .frame(width: 240, height: 110)
        }
        .padding(18)
        .background(MayaTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(MayaTheme.border, lineWidth: 1)
        )
    }
}

// MARK: - Architectural Vehicle Graphic (Procedural Octavia Silhouette)

struct OctaviaContourGraphic: View {
    var body: some View {
        ZStack {
            // Ground reflection shadow
            Ellipse()
                .fill(RadialGradient(
                    colors: [Color.black.opacity(0.6), Color.clear],
                    center: .center,
                    startRadius: 10,
                    endRadius: 100
                ))
                .frame(width: 210, height: 24)
                .offset(y: 42)

            // Vehicle Silhouette Body
            OctaviaChassisPath()
                .stroke(MayaTheme.borderHighlight, lineWidth: 1.5)
                .background(OctaviaChassisPath().fill(MayaTheme.surfaceRaised.opacity(0.8)))

            // Headlight illumination cones (subtle phosphor white/cyan)
            Path { path in
                path.move(to: CGPoint(x: 180, y: 56))
                path.addLine(to: CGPoint(x: 230, y: 50))
                path.addLine(to: CGPoint(x: 220, y: 70))
                path.closeSubpath()
            }
            .fill(LinearGradient(
                colors: [MayaTheme.phosphorCyan.opacity(0.2), Color.clear],
                startPoint: .leading,
                endPoint: .trailing
            ))

            // Grille and Badge Mark
            HStack(spacing: 3) {
                RoundedRectangle(cornerRadius: 1)
                    .fill(MayaTheme.goldLotus)
                    .frame(width: 4, height: 4)
                Text("MAYA")
                    .font(.system(size: 7, weight: .bold, design: .monospaced))
                    .foregroundStyle(MayaTheme.textFaint)
            }
            .offset(x: 58, y: 16)
        }
    }
}

struct OctaviaChassisPath: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        // Front three-quarter aerodynamic fastback profile
        path.move(to: CGPoint(x: 20, y: 72)) // Rear wheel bottom
        path.addQuadCurve(to: CGPoint(x: 48, y: 46), control: CGPoint(x: 25, y: 46)) // Trunk deck
        path.addLine(to: CGPoint(x: 75, y: 44)) // Rear windshield base
        path.addQuadCurve(to: CGPoint(x: 120, y: 24), control: CGPoint(x: 95, y: 24)) // Roofline apex
        path.addQuadCurve(to: CGPoint(x: 170, y: 46), control: CGPoint(x: 150, y: 28)) // Windshield to hood
        path.addQuadCurve(to: CGPoint(x: 210, y: 56), control: CGPoint(x: 195, y: 50)) // Hood to nose
        path.addQuadCurve(to: CGPoint(x: 205, y: 74), control: CGPoint(x: 212, y: 68)) // Front bumper
        path.addLine(to: CGPoint(x: 175, y: 74)) // Front wheel arch right
        path.addArc(center: CGPoint(x: 162, y: 74), radius: 13, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: true)
        path.addLine(to: CGPoint(x: 65, y: 74)) // Rocker panel
        path.addArc(center: CGPoint(x: 52, y: 74), radius: 13, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: true)
        path.addLine(to: CGPoint(x: 20, y: 74)) // Rear lower bumper
        path.closeSubpath()
        return path
    }
}

// MARK: - Quick Stats KPI Row (4 Metric Tiles)

struct QuickStatsKpiRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 12) {
            // 1. Vehicle Health
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(MayaTheme.goldLotus)
                    Text("Vehicle Health")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(MayaTheme.textMuted)
                }

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("98%")
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                        .foregroundStyle(MayaTheme.text)
                    Text("▲ +1%")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(MayaTheme.ok)
                }

                // Health Progress Bar
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(MayaTheme.surfaceRaised)
                            .frame(height: 4)
                        Capsule()
                            .fill(MayaTheme.ok)
                            .frame(width: geo.size.width * 0.98, height: 4)
                    }
                }
                .frame(height: 4)
                .padding(.top, 2)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(MayaTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(MayaTheme.border, lineWidth: 1)
            )

            // 2. Fuel Economy
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "fuelpump.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(MayaTheme.ok)
                    Text("Fuel Economy")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(MayaTheme.textMuted)
                }

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("16.3 km/l")
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                        .foregroundStyle(MayaTheme.text)
                    Text("▲ +0.4")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(MayaTheme.ok)
                }

                // Sparkline
                MiniSparklineShape()
                    .stroke(MayaTheme.ok, lineWidth: 1.5)
                    .frame(height: 10)
                    .padding(.top, 2)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(MayaTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(MayaTheme.border, lineWidth: 1)
            )

            // 3. Next Service
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    HStack(spacing: 6) {
                        Image(systemName: "wrench.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(MayaTheme.phosphorCyan)
                        Text("Next Service")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(MayaTheme.textMuted)
                    }
                    Spacer()
                    Image(systemName: "calendar")
                        .font(.system(size: 10))
                        .foregroundStyle(MayaTheme.textFaint)
                }

                Text("in 12,500 km")
                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                    .foregroundStyle(MayaTheme.text)
                    .padding(.top, 2)

                Text("~ 6 months")
                    .font(.system(size: 10))
                    .foregroundStyle(MayaTheme.textMuted)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(MayaTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(MayaTheme.border, lineWidth: 1)
            )

            // 4. Odometer
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "gauge.with.needle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(MayaTheme.text)
                    Text("Odometer")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(MayaTheme.textMuted)
                }

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("43,713 km")
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundStyle(MayaTheme.text)
                    Text("▲ +120")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(MayaTheme.ok)
                }
                .padding(.top, 2)

                Text("Verified Gateway Telemetry")
                    .font(.system(size: 10))
                    .foregroundStyle(MayaTheme.textFaint)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(MayaTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(MayaTheme.border, lineWidth: 1)
            )
        }
    }
}

// MARK: - Mini Sparkline Shape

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

// MARK: - Car Health Overview Card (Wireframe Schematic + Controller Subsystems)

struct CarHealthOverviewCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Car Health Overview")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(MayaTheme.text)

                Spacer()

                HStack(spacing: 5) {
                    Circle().fill(MayaTheme.ok).frame(width: 5, height: 5)
                    Text("Live")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(MayaTheme.ok)
                }
            }

            HStack(spacing: 14) {
                // Technical Chassis Schematic Outline with Nodes
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(MayaTheme.surfaceRaised)
                        .frame(width: 124, height: 124)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(MayaTheme.border, lineWidth: 1)
                        )

                    // Minimal Chassis Skeleton
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(MayaTheme.borderHighlight, lineWidth: 1)
                        .frame(width: 52, height: 96)

                    // Axle hairlines
                    Rectangle()
                        .fill(MayaTheme.borderHighlight)
                        .frame(width: 72, height: 1)
                        .offset(y: -28)

                    Rectangle()
                        .fill(MayaTheme.borderHighlight)
                        .frame(width: 72, height: 1)
                        .offset(y: 28)

                    // ECU Nodes
                    SchematicNode(label: "ENG", id: "01", x: 0, y: -28)
                    SchematicNode(label: "DSG", id: "02", x: 12, y: -10)
                    SchematicNode(label: "ABS", id: "03", x: -14, y: -10)
                    SchematicNode(label: "GW", id: "19", x: 0, y: 5)
                    SchematicNode(label: "SRS", id: "15", x: 0, y: 24)
                }

                // Subsystem Controller Rows
                VStack(spacing: 3) {
                    SubsystemRow(code: "01", title: "Engine", status: "Normal", isOk: true)
                    SubsystemRow(code: "02", title: "Transmission", status: "Normal", isOk: true)
                    SubsystemRow(code: "03", title: "ABS / ESP", status: "Normal", isOk: true)
                    SubsystemRow(code: "15", title: "Airbags", status: "Normal", isOk: true)
                    SubsystemRow(code: "19", title: "Battery", status: "14.1 V", isOk: true)
                }
            }
        }
        .padding(12)
        .background(MayaTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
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
                .frame(width: 3.5, height: 3.5)
            Text(label)
                .font(.system(size: 7, weight: .bold, design: .monospaced))
                .foregroundStyle(MayaTheme.text)
        }
        .padding(.horizontal, 3)
        .padding(.vertical, 1.5)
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
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 11))
                .foregroundStyle(isOk ? MayaTheme.ok : MayaTheme.warn)

            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(MayaTheme.text)

            Spacer()

            Text(status)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(isOk ? MayaTheme.ok : MayaTheme.warn)
        }
        .frame(height: 22)
        .padding(.horizontal, 6)
    }
}

// MARK: - Performance Trends Card (Smooth Multi-Line Graph)

struct PerformanceTrendsCard: View {
    @State private var selectedRange = "1M"
    let ranges = ["1D", "1W", "1M", "3M", "1Y"]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Performance Trends")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(MayaTheme.text)

                Spacer()

                // Range Selector
                HStack(spacing: 2) {
                    ForEach(ranges, id: \.self) { r in
                        Button {
                            selectedRange = r
                        } label: {
                            Text(r)
                                .font(.system(size: 9, weight: selectedRange == r ? .bold : .medium, design: .monospaced))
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
            HStack(spacing: 12) {
                LegendItem(color: MayaTheme.ok, label: "Fuel Economy")
                LegendItem(color: MayaTheme.phosphorCyan, label: "Engine Temp")
                LegendItem(color: MayaTheme.coralOrange, label: "Battery Voltage")
            }

            // Graph Area with Y-axis markers and grid
            HStack(alignment: .top, spacing: 8) {
                // Y-Axis
                VStack(alignment: .trailing, spacing: 14) {
                    Text("20").font(.system(size: 8, design: .monospaced)).foregroundStyle(MayaTheme.textFaint)
                    Text("15").font(.system(size: 8, design: .monospaced)).foregroundStyle(MayaTheme.textFaint)
                    Text("10").font(.system(size: 8, design: .monospaced)).foregroundStyle(MayaTheme.textFaint)
                }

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
                .frame(height: 60)
            }

            // X-Axis Date markers
            HStack {
                Spacer().frame(width: 18)
                Text("Oct 3").font(.system(size: 8, design: .monospaced)).foregroundStyle(MayaTheme.textFaint)
                Spacer()
                Text("Oct 10").font(.system(size: 8, design: .monospaced)).foregroundStyle(MayaTheme.textFaint)
                Spacer()
                Text("Oct 17").font(.system(size: 8, design: .monospaced)).foregroundStyle(MayaTheme.textFaint)
                Spacer()
                Text("Oct 24").font(.system(size: 8, design: .monospaced)).foregroundStyle(MayaTheme.textFaint)
                Spacer()
                Text("Oct 31").font(.system(size: 8, design: .monospaced)).foregroundStyle(MayaTheme.textFaint)
            }
        }
        .padding(12)
        .background(MayaTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(MayaTheme.border, lineWidth: 1)
        )
    }
}

struct LegendItem: View {
    let color: Color
    let label: String

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 4.5, height: 4.5)
            Text(label)
                .font(.system(size: 9, weight: .medium))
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

// MARK: - Recent Activity Card (Connected Vertical Timeline)

struct RecentActivityCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Recent Activity")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(MayaTheme.text)
                Spacer()
                HStack(spacing: 3) {
                    Text("See all")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(MayaTheme.textMuted)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 8))
                        .foregroundStyle(MayaTheme.textMuted)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                TimelineItemRow(icon: "tuningfork", iconColor: MayaTheme.ok, isGreenDot: true, time: "Today, 9:10 PM", text: "Engine performance optimal")
                TimelineItemRow(icon: "car.fill", iconColor: MayaTheme.ok, isGreenDot: true, time: "Today, 6:32 PM", text: "Short trip completed • 18 km")
                TimelineItemRow(icon: "drop.fill", iconColor: MayaTheme.warn, isGreenDot: false, time: "Yesterday, 8:21 PM", text: "Oil level OK")
                TimelineItemRow(icon: "exclamationmark.triangle", iconColor: MayaTheme.warn, isGreenDot: false, time: "Oct 29, 2026", text: "TPMS check passed")
            }
        }
        .padding(12)
        .background(MayaTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(MayaTheme.border, lineWidth: 1)
        )
    }
}

struct TimelineItemRow: View {
    let icon: String
    let iconColor: Color
    let isGreenDot: Bool
    let time: String
    let text: String

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            // Dot
            Circle()
                .fill(isGreenDot ? MayaTheme.ok : MayaTheme.warn)
                .frame(width: 5, height: 5)

            // Icon inside small circle
            Image(systemName: icon)
                .font(.system(size: 9))
                .foregroundStyle(MayaTheme.textMuted)
                .frame(width: 18, height: 18)
                .background(MayaTheme.surfaceRaised)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 1) {
                Text(time)
                    .font(.system(size: 9))
                    .foregroundStyle(MayaTheme.textFaint)
                Text(text)
                    .font(.system(size: 11))
                    .foregroundStyle(MayaTheme.text)
                    .lineLimit(1)
            }

            Spacer()
        }
        .frame(height: 24)
    }
}

// MARK: - Upcoming Reminders Card

struct UpcomingRemindersCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Upcoming")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(MayaTheme.text)
                Spacer()
                HStack(spacing: 3) {
                    Text("See all")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(MayaTheme.textMuted)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 8))
                        .foregroundStyle(MayaTheme.textMuted)
                }
            }

            VStack(spacing: 5) {
                // Service Reminder (highlighted)
                HStack(spacing: 8) {
                    Image(systemName: "wrench.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(MayaTheme.ok)
                    Text("Service Reminder")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(MayaTheme.ok)
                    Spacer()
                    Text("in 12,500 km")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(MayaTheme.ok)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(MayaTheme.ok.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                // Insurance Renewal
                HStack(spacing: 8) {
                    Image(systemName: "calendar")
                        .font(.system(size: 10))
                        .foregroundStyle(MayaTheme.textMuted)
                    Text("Insurance Renewal")
                        .font(.system(size: 11))
                        .foregroundStyle(MayaTheme.text)
                    Spacer()
                    Text("in 3 months")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(MayaTheme.phosphorCyan)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(MayaTheme.surfaceRaised)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                // Check Tyre Pressure
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 10))
                        .foregroundStyle(MayaTheme.textMuted)
                    Text("Check Tyre Pressure")
                        .font(.system(size: 11))
                        .foregroundStyle(MayaTheme.text)
                    Spacer()
                    Text("in 1 week")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(MayaTheme.textMuted)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(MayaTheme.surfaceRaised)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
        }
        .padding(12)
        .background(MayaTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(MayaTheme.border, lineWidth: 1)
        )
    }
}

// MARK: - Right Copilot Intelligence Panel (340px)

struct CopilotIntelligencePanel: View {
    @Environment(AppModel.self) private var model
    @State private var activeTab: String = "assistant"

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            // Header Tabs: ✦ AI Assistant | Analysis | Reports
            HStack(spacing: 0) {
                TabButton(title: "✦ AI Assistant", isSelected: activeTab == "assistant") {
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

            // Scrollable Intelligence Stream
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    // Welcome Introduction Card
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Maya Copilot")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(MayaTheme.text)
                        Text("Diagnostic intelligence assistant for vehicle telemetry, ECU health, and maintenance planning.")
                            .font(.system(size: 11))
                            .foregroundStyle(MayaTheme.textMuted)
                            .lineSpacing(2)
                    }
                    .padding(10)
                    .background(MayaTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(MayaTheme.border, lineWidth: 1)
                    )

                    // Prompt Suggestion Chips (Exact matches from the design reference)
                    VStack(alignment: .leading, spacing: 5) {
                        CopilotChipWithIcon(icon: "chart.line.downtrend.xyaxis", text: "Why did my fuel economy drop?") {
                            model.sendCopilotQuery("Why did my fuel economy drop?")
                        }
                        CopilotChipWithIcon(icon: "wrench.and.screwdriver", text: "Check for issues in the engine") {
                            model.sendCopilotQuery("Check for issues in the engine")
                        }
                        CopilotChipWithIcon(icon: "calendar.badge.clock", text: "Plan my next service") {
                            model.sendCopilotQuery("Plan my next service")
                        }
                        CopilotChipWithIcon(icon: "mappin.and.ellipse", text: "Summarize my recent trips") {
                            model.sendCopilotQuery("Summarize my recent trips")
                        }
                    }

                    // User & Assistant Chat Messages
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

                    // Predictive Telemetry Insight Card
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Image(systemName: "lightbulb.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(MayaTheme.goldLotus)
                            Text("Insights for you")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(MayaTheme.text)
                        }

                        Text("Your fuel economy is 3% better than last month. Engine temperature is well within range.")
                            .font(.system(size: 11))
                            .foregroundStyle(MayaTheme.textMuted)
                            .lineSpacing(2)

                        MiniSparklineShape()
                            .stroke(MayaTheme.ok, lineWidth: 1.5)
                            .frame(height: 12)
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
                // Text input row
                HStack(spacing: 6) {
                    TextField("Ask anything about your car...", text: $model.copilotInputText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundStyle(MayaTheme.text)
                        .onSubmit {
                            model.sendCopilotQuery(model.copilotInputText)
                        }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(MayaTheme.surfaceRaised)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(MayaTheme.border, lineWidth: 1)
                )

                // Input control buttons: Attach, Live Data pill, Mic, Send
                HStack(spacing: 8) {
                    Button {
                        // Attach file
                    } label: {
                        Image(systemName: "paperclip")
                            .font(.system(size: 11))
                            .foregroundStyle(MayaTheme.textMuted)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Attach diagnostic file")

                    // Live Data pill
                    HStack(spacing: 4) {
                        Circle().fill(MayaTheme.ok).frame(width: 4, height: 4)
                        Text("Live Data")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(MayaTheme.ok)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(MayaTheme.surfaceRaised)
                    .clipShape(Capsule())

                    Spacer()

                    // Voice waveform / mic button
                    Button {
                        // Mic input
                    } label: {
                        Image(systemName: "waveform")
                            .font(.system(size: 11))
                            .foregroundStyle(MayaTheme.textMuted)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Voice input")

                    // Circular send button with arrow
                    Button {
                        model.sendCopilotQuery(model.copilotInputText)
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(MayaTheme.bg)
                            .frame(width: 22, height: 22)
                            .background(MayaTheme.ok)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Send query to Copilot")
                    .disabled(model.copilotInputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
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
                .font(.system(size: 10, weight: isSelected ? .semibold : .regular))
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity)
                .background(isSelected ? MayaTheme.surface : Color.clear)
                .foregroundStyle(isSelected ? MayaTheme.primaryAccent : MayaTheme.textMuted)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct CopilotChipWithIcon: View {
    let icon: String
    let text: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 10))
                    .foregroundStyle(MayaTheme.textMuted)
                    .frame(width: 14)

                Text(text)
                    .font(.system(size: 10))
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
            HStack(spacing: 5) {
                Image(systemName: "lightbulb")
                    .font(.system(size: 10))
                    .foregroundStyle(MayaTheme.goldLotus)
                Text("Pro Tip:")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(MayaTheme.goldLotus)
                Text("Keep tyre pressure at 33 PSI for the best mileage and ride comfort.")
                    .font(.system(size: 10))
                    .foregroundStyle(MayaTheme.textMuted)
            }

            Spacer()

            HStack(spacing: 6) {
                Image(systemName: "leaf.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(MayaTheme.ok)
                Text("Driving Smart. Living Better.")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(MayaTheme.ok)

                Text("·")
                    .foregroundStyle(MayaTheme.textFaint)

                Text("Zero Transmit Tripwire Active")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(MayaTheme.textFaint)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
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
                    Text("No frames yet. Load a fixture in Replay Lab or connect to the bus to stream frames.")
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
                    Text("No fixtures found. Add CAN log files (.jsonl) to the fixtures directory to replay them.")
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
