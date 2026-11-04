import MayaKit
import MayaUI
import SwiftUI

struct ToolbarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let entry = SidebarItem.sidebarEntries(developerMode: true).first { $0.item == model.selection }
        HStack(spacing: MayaSpace.s12) {
            breadcrumb(entry, palette: palette)
            Spacer()
            Button {
                model.palettePresented = true
            } label: {
                HStack(spacing: MayaSpace.s8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                    Text("Search or ask Maya")
                        .font(MayaType.body)
                    Spacer()
                    Text("⌘K")
                        .font(MayaType.caption)
                }
                .foregroundStyle(palette.muted)
                .padding(.horizontal, MayaSpace.s12)
                .padding(.vertical, MayaSpace.s8)
                .frame(width: 280)
                .mayaControlChrome()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open command palette")
            .accessibilityHint("Search destinations, load a fixture, or ask Maya")
            if let name = model.loadedFixtureName, model.isConnected {
                HStack(spacing: MayaSpace.s4) {
                    Text("Replay")
                    Text(name)
                        .lineLimit(1)
                }
                .font(MayaType.caption)
                .foregroundStyle(MayaPalette.watch)
                .padding(.horizontal, MayaSpace.s8)
                .padding(.vertical, MayaSpace.s4)
                .background(MayaPalette.watch.opacity(0.14))
                .clipShape(Capsule())
                .accessibilityLabel("Replay, \(name)")
            }
            Circle()
                .fill(model.isConnected ? MayaPalette.ok : palette.faint)
                .frame(width: 6, height: 6)
                .accessibilityLabel(model.isConnected ? "Core connected" : "Core offline")
        }
        .padding(.horizontal, MayaSpace.s16)
        .frame(height: 48)
        .background(palette.background)
        .overlay(alignment: .bottom) {
            Rectangle().fill(palette.hairline).frame(height: 1)
        }
    }

    private func breadcrumb(_ entry: SidebarEntry?, palette: MayaPalette) -> some View {
        let label = model.selection.displayLabel
        return HStack(spacing: MayaSpace.s4) {
            if let section = entry?.section, !section.isEmpty {
                Text(section)
                    .foregroundStyle(palette.faint)
                Text("›")
                    .foregroundStyle(palette.faint)
            }
            Text(label)
                .foregroundStyle(palette.text)
        }
        .font(MayaType.body)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(entry?.section.isEmpty == false ? "\(entry?.section ?? ""), \(label)" : label)
    }
}
