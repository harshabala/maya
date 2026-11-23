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
                focused ? palette.lotus.opacity(0.6) : palette.hairlineStrong,
                lineWidth: 1
            )
        )
        .shadow(color: focused ? palette.lotus.opacity(0.18) : .black.opacity(colorScheme == .dark ? 0.4 : 0.08), radius: focused ? 14 : 18, y: 6)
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
            Image(systemName: "arrow.up")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(enabled ? Color(hex: 0x16130A) : palette.faint)
                .frame(width: 28, height: 28)
                .background(enabled ? palette.lotus : palette.raised, in: Circle())
                .shadow(color: enabled ? palette.lotus.opacity(0.45) : .clear, radius: 6)
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(!enabled)
        .accessibilityLabel("Send")
        .animation(MayaMotion.choose(MayaMotion.hover, reduceMotion: reduceMotion), value: enabled)
    }
}
