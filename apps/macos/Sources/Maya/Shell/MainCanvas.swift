import MayaKit
import MayaUI
import SwiftUI

struct MainCanvas: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if model.coreOffline {
                    CoreOfflineView()
                } else {
                    VStack(spacing: 0) {
                        if model.showsNotConnected, model.selection != .overview {
                            NotConnectedCard()
                                .padding(.horizontal, MayaSpace.s24)
                                .padding(.top, MayaSpace.s16)
                        }
                        Group {
                            if model.ipcState == .connecting {
                                ConnectingSkeleton()
                            } else {
                                destination
                            }
                        }
                            .id(model.selection)
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .opacity.combined(with: .offset(y: 8))
                            )
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    // Scroll content passes beneath the floating bar instead of stopping above it.
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        if model.showsFloatingAskBar {
                            AskBar()
                                .padding(.top, MayaSpace.s24)
                                .background(alignment: .bottom) {
                                    // Content fades out beneath the bar instead of colliding with it.
                                    LinearGradient(
                                        colors: [MayaPalette(colorScheme).background.opacity(0), MayaPalette(colorScheme).background.opacity(0.92)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                    .allowsHitTesting(false)
                                }
                                .transition(.opacity.combined(with: .offset(y: 12)))
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(MayaMotion.choose(MayaMotion.screen, reduceMotion: reduceMotion), value: model.selection)
            .animation(MayaMotion.screen, value: model.showsFloatingAskBar)
            StatusBar()
        }
        .background(AmbientBackground())
        .toolbar { ShellToolbar() }
        .navigationTitle("")
    }

    @ViewBuilder
    private var destination: some View {
        switch model.selection {
        case .overview:
            HomeView()
        case .health:
            HealthView()
        case .liveData:
            LiveDataView()
        case .trips:
            HonestDestination(
                title: "Trips",
                reason: "Trips will list drives once the bus can be split into journeys. Nothing is recorded to segment yet."
            )
        case .diagnostics:
            DiagnosticsLabView()
        case .faults:
            FaultsView()
        case .modules:
            ModulesView()
        case .maintenance:
            HonestDestination(
                title: "Maintenance",
                reason: "Maintenance will keep service records and reminders. No service history is stored in this phase."
            )
        case .library:
            HonestDestination(
                title: "Library",
                reason: "Library will hold manuals and procedures for this vehicle. No documents are installed."
            )
        case .insights:
            HonestDestination(
                title: "Insights",
                reason: "Insights will show what Maya has noticed from history. There is no findings source in this phase."
            )
        case .replay:
            ReplayLabView()
        case .settings:
            SettingsView()
        case .features, .changes, .research:
            HonestDestination(
                title: model.selection.displayLabel,
                reason: "This destination stays hidden until a later phase. It is not a place to write to the car."
            )
        }
    }
}

/// A destination that exists but has no data source yet: what will appear, and what it needs.
struct HonestDestination: View {
    var title: String
    var reason: String
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(spacing: MayaSpace.s16) {
            ZStack {
                Circle()
                    .strokeBorder(palette.hairlineStrong, style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
                    .frame(width: 88, height: 88)
                Circle()
                    .fill(palette.surface)
                    .frame(width: 64, height: 64)
                    .overlay(Circle().strokeBorder(palette.hairline, lineWidth: 1))
                Image(systemName: model.selection.iconName)
                    .font(.system(size: 22, weight: .light))
                    .foregroundStyle(palette.muted)
            }
            Text(title)
                .font(MayaType.title)
                .foregroundStyle(palette.text)
            Text(reason)
                .font(MayaType.body)
                .foregroundStyle(palette.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(MayaSpace.s32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Shared page frame: a title band, generous gutters, and a readable maximum width.
struct Page<Content: View>: View {
    var title: String
    var subtitle: String?
    @ViewBuilder var content: Content
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        ScrollView {
            VStack(alignment: .leading, spacing: MayaSpace.s20) {
                VStack(alignment: .leading, spacing: MayaSpace.s4) {
                    Text(title)
                        .font(MayaType.title)
                        .foregroundStyle(palette.text)
                    if let subtitle {
                        Text(subtitle)
                            .font(MayaType.body)
                            .foregroundStyle(palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                content
            }
            .padding(.horizontal, MayaSpace.s24)
            .padding(.top, MayaSpace.s20)
            .padding(.bottom, MayaSpace.s24)
            .frame(maxWidth: 1180, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }
}

/// Shown while the core starts: the shape of Home, shimmering, with no numbers in it.
struct ConnectingSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: MayaSpace.s20) {
            SkeletonBlock(height: 34).frame(width: 280)
            SkeletonBlock(height: 18).frame(width: 520)
            SkeletonBlock(height: 140, radius: MayaRadius.hero)
            SkeletonBlock(height: 300, radius: MayaRadius.hero)
            HStack(spacing: MayaSpace.s16) {
                SkeletonBlock(height: 180, radius: MayaRadius.card)
                SkeletonBlock(height: 180, radius: MayaRadius.card)
            }
        }
        .padding(MayaSpace.s24)
        .frame(maxWidth: 1180, maxHeight: .infinity, alignment: .topLeading)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Starting the core")
    }
}
