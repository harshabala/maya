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
            Color.black.opacity(colorScheme == .dark ? 0.45 : 0.18)
                .ignoresSafeArea()
                .onTapGesture { model.palettePresented = false }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: MayaSpace.s12) {
                    LotusGlyph(size: 16)
                    TextField("Search destinations, recordings, or ask Maya", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 15))
                        .foregroundStyle(palette.text)
                        .focused($focused)
                        .accessibilityLabel("Command palette search")
                    Text("esc")
                        .font(MayaType.caption)
                        .foregroundStyle(palette.faint)
                }
                .padding(.horizontal, MayaSpace.s16)
                .frame(height: 52)
                Rectangle().fill(palette.hairline).frame(height: 1)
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
                Rectangle().fill(palette.hairline).frame(height: 1)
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
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: MayaRadius.hero, style: .continuous))
            .background(palette.surface.opacity(0.85), in: RoundedRectangle(cornerRadius: MayaRadius.hero, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: MayaRadius.hero, style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [palette.lip, palette.hairlineStrong], startPoint: .top, endPoint: .bottom),
                        lineWidth: 1
                    )
            )
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.55 : 0.18), radius: 40, y: 20)
            .scaleEffect(shown || reduceMotion ? 1 : 0.98)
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

    private func icon(_ command: PaletteCommand) -> String {
        switch command.action {
        case .go(let item): return item.iconName
        case .loadFixture: return "play.circle"
        case .pauseStream: return model.isStreamPaused ? "play.fill" : "pause.fill"
        case .ask: return "bubble.left"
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
                        Image(systemName: icon(command))
                            .font(.system(size: 13))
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
                    Image(systemName: "return")
                        .font(.system(size: 10, weight: .semibold))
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
