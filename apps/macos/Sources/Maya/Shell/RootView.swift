import MayaKit
import MayaUI
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = MayaPalette(colorScheme)
        ZStack {
            NavigationSplitView {
                SidebarView()
                    .navigationSplitViewColumnWidth(min: 200, ideal: 212, max: 260)
            } detail: {
                // Closed until a value is clicked, so the page has the whole window. A plain
                // stack, not `.inspector`: that one pushes past the window instead of
                // narrowing the page.
                HStack(spacing: 0) {
                    MainCanvas()
                    if model.rightColumnVisible {
                        RightColumn()
                            .frame(width: 320)
                            .overlay(alignment: .leading) { Rule(.vertical) }
                            .transition(reduceMotion ? .opacity : .move(edge: .trailing))
                    }
                }
                .clipped()
                .background(palette.background.ignoresSafeArea())
                .toolbar { ShellToolbar() }
                .toolbarBackground(palette.chrome, for: .windowToolbar)
                .navigationTitle("")
            }
            if model.palettePresented {
                // Esc, a click outside, or running a command all fade it out. Its entrance
                // is the palette's own short spring.
                CommandPalette()
                    .transition(.opacity)
            }
        }
        .animation(MayaMotion.choose(MayaMotion.palette, reduceMotion: reduceMotion), value: model.palettePresented)
        // The Inspector opens however it is triggered: a click on any value, ⌥⌘I, Ask.
        .animation(MayaMotion.choose(MayaMotion.screen, reduceMotion: reduceMotion), value: model.rightColumnVisible)
        .background(palette.background.ignoresSafeArea())
        // Home and Health both speak of weak spots, so they are read as soon as the core answers.
        .task(id: model.isConnected) { if model.isConnected { await model.refreshFailures() } }
        .environment(\.inspectReading) { label, reading in
            model.inspect(label: label, reading: reading)
        }
        .environment(\.inspectKey) { key, label in
            model.inspect(key, label: label)
        }
    }
}

struct ShellCommands: Commands {
    var model: AppModel

    var body: some Commands {
        CommandMenu("View") {
            Button("Command Palette") { model.palettePresented = true }
                .keyboardShortcut("k", modifiers: .command)
            Button(model.rightColumnVisible ? "Hide Inspector" : "Show Inspector") {
                // The canvas reflows as the column slides in (PRD §11); RootView animates it.
                model.rightColumnVisible.toggle()
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
        }
        CommandMenu("Go") {
            let entries = SidebarItem.sidebarEntries(developerMode: model.developerMode)
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                Button(entry.item.displayLabel) { model.selection = entry.item }
                    .keyboardShortcut(goShortcut(index))
            }
        }
    }

    private func goShortcut(_ index: Int) -> KeyboardShortcut? {
        guard index < 9 else { return nil }
        return KeyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
    }
}
