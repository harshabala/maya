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
                        .transition(.opacity)
                } else {
                    VStack(spacing: 0) {
                        if model.showsNotConnected, model.selection != .overview {
                            NotConnectedCard()
                                .padding(.horizontal, PageLayout.gutter)
                                .padding(.top, MayaSpace.s16)
                                .transition(.opacity)
                        }
                        Group {
                            if model.ipcState == .connecting {
                                ConnectingSkeleton()
                            } else {
                                destination
                            }
                        }
                            .id(model.selection)
                            // Navigation is frequent (and often ⌘1–9): a short cross-fade only.
                            .transition(.opacity)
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
                                .transition(MayaMotion.rise(reduceMotion, by: 12))
                        }
                    }
                }
            }
            // Zero minimums: a page never makes the window's content larger than the window.
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .clipped()
            .animation(MayaMotion.choose(MayaMotion.nav, reduceMotion: reduceMotion), value: model.selection)
            .animation(MayaMotion.choose(MayaMotion.screen, reduceMotion: reduceMotion), value: model.showsFloatingAskBar)
            .animation(MayaMotion.fade, value: model.coreOffline)
            .animation(MayaMotion.fade, value: model.showsNotConnected)
            StatusBar()
        }
        .background(MayaPalette(colorScheme).background.ignoresSafeArea())
    }

    @ViewBuilder
    private var destination: some View {
        switch model.selection {
        case .overview: HomeView()
        case .health: HealthView()
        case .insights: InsightsView()
        case .liveData: LiveDataView()
        case .observability: ObservabilityView()
        case .faults: FaultsView()
        case .diagnostics: DiagnosticsLabView()
        case .twin: TwinView()
        case .modules: ModulesView()
        case .planned: PlannedView()
        case .replay: ReplayLabView()
        case .settings: SettingsView()
        }
    }
}

/// Shown while the core starts: the shape of Home, shimmering, with no numbers in it.
struct ConnectingSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: MayaSpace.s20) {
            SkeletonBlock(height: 34).frame(width: 280)
            SkeletonBlock(height: 18).frame(width: 520)
            SkeletonBlock(height: 380, radius: MayaRadius.hero)
            HStack(spacing: MayaSpace.s16) {
                SkeletonBlock(height: 180, radius: MayaRadius.card)
                SkeletonBlock(height: 180, radius: MayaRadius.card)
            }
        }
        .pageFrame()
        .frame(maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Starting up")
    }
}
