import MayaKit
import MayaUI
import SwiftUI

/// Native unified toolbar: breadcrumb, the ⌘K field, and the source capsule.
struct ShellToolbar: ToolbarContent {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some ToolbarContent {
        let palette = MayaPalette(colorScheme)
        let entry = SidebarItem.sidebarEntries(developerMode: true).first { $0.item == model.selection }
        ToolbarItem(placement: .navigation) {
            breadcrumb(entry, palette: palette)
        }
        ToolbarItem(placement: .primaryAction) {
            HStack(spacing: MayaSpace.s12) {
                sourceLabel(palette)
                searchButton(palette)
            }
        }
    }

    @ViewBuilder
    private func sourceLabel(_ palette: MayaPalette) -> some View {
        let replay = model.loadedFixtureName.flatMap { model.isConnected ? $0 : nil }
        let color = replay != nil ? MayaPalette.watch : (model.coreOffline ? MayaPalette.fault : MayaPalette.info)
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
                .shadow(color: color.opacity(0.7), radius: 3)
            Text(replay.map { "Replay of \($0)" } ?? model.connectionPillLabel)
                .font(MayaType.caption)
                .foregroundStyle(replay != nil ? color : palette.muted)
                .lineLimit(1)
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }

    private func searchButton(_ palette: MayaPalette) -> some View {
        Button {
            model.palettePresented = true
        } label: {
            HStack(spacing: MayaSpace.s8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.faint)
                Text("Search or ask Maya")
                    .font(MayaType.body)
                    .foregroundStyle(palette.muted)
                Spacer(minLength: MayaSpace.s16)
                Text("⌘K")
                    .font(MayaType.caption)
                    .foregroundStyle(palette.faint)
            }
            .padding(.horizontal, MayaSpace.s12)
            .frame(width: 260, height: 26)
            .background(palette.raised.opacity(colorScheme == .dark ? 0.7 : 1), in: RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous).strokeBorder(palette.hairline, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open command palette")
        .accessibilityHint("Search destinations, load a fixture, or ask Maya")
    }

    private func breadcrumb(_ entry: SidebarEntry?, palette: MayaPalette) -> some View {
        let label = model.selection.displayLabel
        return HStack(spacing: 6) {
            if let section = entry?.section, !section.isEmpty {
                Text(section)
                    .foregroundStyle(palette.faint)
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(palette.faint)
            }
            Text(label)
                .font(MayaType.bodyEmphasis)
                .foregroundStyle(palette.text)
        }
        .font(MayaType.body)
        .padding(.leading, MayaSpace.s8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(entry?.section.isEmpty == false ? "\(entry?.section ?? ""), \(label)" : label)
    }
}
