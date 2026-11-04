import MayaKit
import MayaUI
import SwiftUI

struct MainCanvas: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(spacing: 0) {
            ToolbarView()
            Group {
                if model.coreOffline {
                    CoreOfflineView()
                } else {
                    GeometryReader { geo in
                        VStack(spacing: 0) {
                            if model.showsNotConnected {
                                NotConnectedCard()
                                    .padding(.horizontal, MayaSpace.s16)
                                    .padding(.top, MayaSpace.s16)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            destination
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .clipped()
                            Color.clear
                                .frame(height: MayaSpace.s32 + MayaSpace.s32 + MayaSpace.s16)
                                .layoutPriority(1)
                        }
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                        .overlay(alignment: .bottom) { AskBar() }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            StatusBar()
        }
        .background(palette.background)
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

struct HonestDestination: View {
    var title: String
    var reason: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        ScrollView {
            VStack(alignment: .leading, spacing: MayaSpace.s16) {
                Text(title)
                    .font(MayaType.headline)
                    .foregroundStyle(palette.text)
                Card {
                    EmptyState(reason: reason)
                }
            }
            .padding(MayaSpace.s16)
        }
        .background(palette.background)
    }
}
