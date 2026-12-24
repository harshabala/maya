import MayaKit
import MayaUI
import SwiftUI

/// The window's toolbar: where the data comes from, the ⌘K field, and the Inspector toggle.
/// The page names itself, so there is no breadcrumb.
struct ShellToolbar: ToolbarContent {
    @Environment(AppModel.self) private var model

    var body: some ToolbarContent {
        if #available(macOS 26.0, *) {
            // The controls draw their own chrome; the system's glass would be a second one.
            items(ToolbarItem(placement: .navigation) { SourceLabel() }.sharedBackgroundVisibility(.hidden),
                  ToolbarItem(placement: .primaryAction) { controls }.sharedBackgroundVisibility(.hidden))
        } else {
            items(ToolbarItem(placement: .navigation) { SourceLabel() },
                  ToolbarItem(placement: .primaryAction) { controls })
        }
    }

    @ToolbarContentBuilder
    private func items(_ source: some ToolbarContent, _ controls: some ToolbarContent) -> some ToolbarContent {
        source
        controls
    }

    private var controls: some View {
        HStack(spacing: MayaSpace.s8) {
            SearchField()
            IconButton(
                .sidebarSimple,
                label: model.rightColumnVisible ? "Hide inspector" : "Show inspector",
                isOn: model.rightColumnVisible
            ) {
                model.rightColumnVisible.toggle()
            }
            // Phosphor draws the panel on the left; ours is on the right.
            .scaleEffect(x: -1)
        }
    }
}

/// What is feeding the numbers. It always says when that is not this car.
private struct SourceLabel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let tone: MayaTone = model.isConnected && model.loadedFixtureName != nil ? .watch : (model.coreOffline ? .fault : .info)
        HStack(spacing: 6) {
            StatusDot(tone)
            Text(model.sourceStatus)
                .font(MayaType.caption)
                .foregroundStyle(tone == .info ? palette.muted : palette.tone(tone))
                .lineLimit(1)
        }
        .fixedSize()
        .padding(.leading, MayaSpace.s8)
        .accessibilityElement(children: .combine)
    }
}

private struct SearchField: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @State private var hovering = false

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let shape = RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous)
        Button {
            model.palettePresented = true
        } label: {
            HStack(spacing: MayaSpace.s8) {
                Icon(.magnifyingGlass, size: 14)
                Text("Search or ask Maya")
                    .font(MayaType.body)
                Spacer(minLength: MayaSpace.s16)
                Text("⌘K")
                    .font(MayaType.caption)
                    .foregroundStyle(palette.faint)
            }
            .foregroundStyle(palette.muted)
            .padding(.horizontal, MayaSpace.s8)
            .frame(width: 232, height: 28)
            .background(hovering ? palette.hover : palette.raised, in: shape)
            .overlay(shape.strokeBorder(palette.hairlineStrong, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(PressableButtonStyle())
        .onHover { hovering = $0 }
        .animation(MayaMotion.hover, value: hovering)
        .accessibilityLabel("Open command palette")
        .accessibilityHint("Search destinations, load a fixture, or ask Maya")
    }
}
