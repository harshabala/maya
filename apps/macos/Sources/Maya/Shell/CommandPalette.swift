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
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
        ZStack(alignment: .top) {
            palette.scrim
                .ignoresSafeArea()
                .onTapGesture { model.palettePresented = false }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: MayaSpace.s12) {
                    Icon(.magnifyingGlass)
                        .foregroundStyle(palette.muted)
                        .frame(width: 20)
                    TextField("Search destinations, recordings, or ask Maya", text: $query)
                        .textFieldStyle(.plain)
                        .font(MayaType.field)
                        .foregroundStyle(palette.text)
                        .focused($focused)
                        .accessibilityLabel("Command palette search")
                    Text("esc")
                        .font(MayaType.caption)
                        .foregroundStyle(palette.faint)
                }
                .padding(.horizontal, MayaSpace.s20)
                .frame(height: 52)
                Rule()
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 1) {
                            ForEach(Array(rows.enumerated()), id: \.element.id) { offset, command in
                                commandRow(command, selected: offset == index, palette: palette)
                                    .id(command.id)
                            }
                        }
                        .padding(MayaSpace.s8)
                        // No animation while typing: results update every keystroke.
                    }
                    .frame(maxHeight: 340)
                    .onChange(of: index) { _, newValue in
                        guard rows.indices.contains(newValue) else { return }
                        proxy.scrollTo(rows[newValue].id, anchor: .center)
                    }
                }
                Rule()
                HStack(spacing: MayaSpace.s16) {
                    hint("↑↓", "move")
                    hint("↩", "open")
                    Spacer()
                    Text("Maya is read-only")
                }
                .font(MayaType.caption)
                .foregroundStyle(palette.faint)
                .padding(.horizontal, MayaSpace.s16)
                .frame(height: 32)
            }
            .frame(width: 600)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: MayaRadius.hero, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: MayaRadius.hero, style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [palette.lip, palette.hairlineStrong], startPoint: .top, endPoint: .bottom),
                        lineWidth: 1
                    )
            )
            .shadow(color: palette.floatingShadow.color, radius: palette.floatingShadow.radius, y: palette.floatingShadow.y)
            .scaleEffect(shown || reduceMotion ? 1 : 0.96, anchor: .top)
            .opacity(shown ? 1 : 0)
            .padding(.top, 96)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Command palette")
        }
        .onAppear {
            query = model.paletteQuery
            model.paletteQuery = ""
            focused = true
            installMonitor()
            withAnimation(MayaMotion.choose(MayaMotion.palette, reduceMotion: reduceMotion)) { shown = true }
        }
        .onDisappear { removeMonitor() }
        .onChange(of: query) { _, _ in
            index = 0
        }
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(key)
            Text(label)
        }
    }

    private func icon(_ command: PaletteCommand) -> IconName {
        switch command.action {
        case .go(let item): return item.icon
        case .loadFixture: return .filmStrip
        case .pauseStream: return model.isStreamPaused ? .play : .pause
        case .ask: return .cursorClick
        }
    }

    private func commandRow(_ command: PaletteCommand, selected: Bool, palette: MayaPalette) -> some View {
        let isAsk: Bool = {
            if case .ask = command.action { return true }
            return false
        }()
        return Button {
            run(command)
        } label: {
            HStack(spacing: MayaSpace.s12) {
                Group {
                    if isAsk {
                        LotusGlyph(size: 14)
                    } else {
                        Icon(icon(command))
                            .foregroundStyle(selected ? palette.lotus : palette.muted)
                    }
                }
                .frame(width: 20)
                Text(command.title)
                    .font(MayaType.body)
                    .foregroundStyle(isAsk ? palette.lotus : palette.text)
                    .lineLimit(1)
                Spacer()
                if let subtitle = command.subtitle {
                    Text(subtitle)
                        .font(MayaType.caption)
                        .foregroundStyle(palette.faint)
                }
                if selected {
                    Icon(.arrowElbowDownLeft, size: MayaIconSize.small)
                        .foregroundStyle(palette.faint)
                }
            }
            .padding(.horizontal, MayaSpace.s12)
            .frame(height: 36)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mayaSelectionChrome(isSelected: selected)
            .contentShape(Rectangle())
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
