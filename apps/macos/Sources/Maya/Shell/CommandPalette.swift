import AppKit
import MayaKit
import MayaUI
import SwiftUI

struct CommandPalette: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @State private var query = ""
    @State private var index = 0
    @State private var monitor: Any?
    @FocusState private var focused: Bool

    private var commands: [PaletteCommand] {
        PaletteCommands.list(
            destinations: SidebarItem.sidebarEntries(developerMode: model.developerMode),
            fixtures: model.fixtures,
            query: query,
            streamPaused: model.isStreamPaused
        )
    }

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let rows = commands
        ZStack {
            palette.background.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture { model.palettePresented = false }
            Card {
                VStack(alignment: .leading, spacing: 0) {
                    TextField("Search destinations, fixtures, or ask Maya", text: $query)
                        .textFieldStyle(.plain)
                        .font(MayaType.body)
                        .foregroundStyle(palette.text)
                        .focused($focused)
                        .padding(MayaSpace.s16)
                        .accessibilityLabel("Command palette search")
                    Rectangle().fill(palette.hairline).frame(height: 1)
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 2) {
                                ForEach(Array(rows.enumerated()), id: \.element.id) { offset, command in
                                    commandRow(command, selected: offset == index, palette: palette)
                                        .id(command.id)
                                }
                            }
                            .padding(MayaSpace.s8)
                        }
                        .frame(maxHeight: 320)
                        .onChange(of: index) { _, newValue in
                            guard rows.indices.contains(newValue) else { return }
                            proxy.scrollTo(rows[newValue].id, anchor: .center)
                        }
                    }
                }
            }
            .frame(width: 560)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Command palette")
        }
        .onAppear {
            query = model.paletteQuery
            focused = true
            installMonitor()
        }
        .onDisappear { removeMonitor() }
        .onChange(of: query) { _, _ in
            index = 0
        }
    }

    private func commandRow(_ command: PaletteCommand, selected: Bool, palette: MayaPalette) -> some View {
        Button {
            run(command)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(command.title)
                        .font(MayaType.body)
                        .foregroundStyle(selected ? palette.lotus : palette.text)
                    if let subtitle = command.subtitle {
                        Text(subtitle)
                            .font(MayaType.caption)
                            .foregroundStyle(palette.faint)
                    }
                }
                Spacer()
            }
            .padding(.horizontal, MayaSpace.s12)
            .padding(.vertical, MayaSpace.s8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mayaSelectionChrome(isSelected: selected)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(command.title)
        .accessibilityHint("Activate")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func run(_ command: PaletteCommand) {
        switch command.action {
        case .go(let item):
            model.selection = item
            model.palettePresented = false
        case .loadFixture(let path):
            model.palettePresented = false
            Task { await model.loadFixture(path) }
        case .pauseStream:
            model.isStreamPaused.toggle()
            model.palettePresented = false
        case .ask(let text):
            model.showAsk(query: text.isEmpty ? nil : text)
        }
    }

    private func installMonitor() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let rows = commands
            switch event.keyCode {
            case 126:
                index = max(0, index - 1)
                return nil
            case 125:
                index = min(max(rows.count - 1, 0), index + 1)
                return nil
            case 36, 76:
                if rows.indices.contains(index) { run(rows[index]) }
                return nil
            case 53:
                model.palettePresented = false
                return nil
            default:
                return event
            }
        }
    }

    private func removeMonitor() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}
