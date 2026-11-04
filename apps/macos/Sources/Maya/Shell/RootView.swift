import MayaKit
import MayaUI
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let visibility = Binding<NavigationSplitViewVisibility>(
            get: { model.rightColumnVisible ? .all : .doubleColumn },
            set: { model.rightColumnVisible = ($0 != .doubleColumn) }
        )
        ZStack {
            NavigationSplitView(columnVisibility: visibility) {
                SidebarView()
                    .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 260)
            } content: {
                MainCanvas()
            } detail: {
                RightColumn()
                    .navigationSplitViewColumnWidth(min: 280, ideal: 340, max: 420)
            }
            .navigationSplitViewStyle(.balanced)
            if model.palettePresented {
                CommandPalette()
            }
        }
        .background(palette.background.ignoresSafeArea())
        .background {
            Button("Command palette") { model.palettePresented = true }
                .keyboardShortcut("k", modifiers: .command)
                .hidden()
            Button("Toggle inspector") { model.rightColumnVisible.toggle() }
                .keyboardShortcut("i", modifiers: [.command, .option])
                .hidden()
        }
    }
}

typealias OverviewView = HomeView
typealias EnhancedOverviewView = HomeView
typealias HomeIntelligenceView = HomeView
typealias MayaIntelligenceSidebar = SidebarView
typealias GlobalOmnibarHeader = ToolbarView
typealias CopilotIntelligencePanel = AskColumn
typealias GlobalProTipFooter = StatusBar
