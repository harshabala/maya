import MayaKit
import MayaUI
import SwiftUI

/// Floating composer at the bottom of the canvas. Submitting opens Ask Maya in the
/// right column, which then owns the conversation; this bar hides while it does.
struct AskBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool

    var body: some View {
        let palette = MayaPalette(colorScheme)
        @Bindable var model = model
        let empty = model.omnibarQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        HStack(spacing: MayaSpace.s12) {
            LotusGlyph(size: 16, mood: model.coreOffline ? .absent : .present)
            TextField("Ask Maya about what's on screen", text: $model.omnibarQuery)
                .textFieldStyle(.plain)
                .font(MayaType.body)
                .foregroundStyle(palette.text)
                .focused($focused)
                .onSubmit { submit() }
                .accessibilityLabel("Ask Maya")
            SendButton(enabled: !empty) { submit() }
        }
        .padding(.leading, MayaSpace.s16)
        .padding(.trailing, MayaSpace.s8)
        .frame(height: 44)
        .frame(maxWidth: 600)
        .background(.ultraThinMaterial, in: Capsule())
        .background(palette.surface.opacity(0.6), in: Capsule())
        .overlay(
            Capsule().strokeBorder(
                focused ? palette.lotus : palette.hairlineStrong,
                lineWidth: focused ? 2 : 1
            )
        )
        .shadow(color: palette.floatingShadow.color, radius: palette.floatingShadow.radius, y: palette.floatingShadow.y)
        .animation(MayaMotion.choose(MayaMotion.hover, reduceMotion: reduceMotion), value: focused)
        .padding(.bottom, MayaSpace.s16)
        .frame(maxWidth: .infinity)
    }

    private func submit() {
        let query = model.omnibarQuery
        model.omnibarQuery = ""
        model.showAsk(query: query)
    }
}

/// Round gold send button. Dims, but stays visible, when there is nothing to send.
struct SendButton: View {
    var enabled: Bool
    var action: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = MayaPalette(colorScheme)
        Button(action: action) {
            Icon(.arrowUp, size: MayaIconSize.small)
                .foregroundStyle(enabled ? palette.onLotus : palette.faint)
                .frame(width: 28, height: 28)
                .background(enabled ? palette.lotus : palette.raised, in: Circle())
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(!enabled)
        .accessibilityLabel("Send")
        .animation(MayaMotion.choose(MayaMotion.hover, reduceMotion: reduceMotion), value: enabled)
    }
}
