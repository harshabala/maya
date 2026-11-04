import MayaKit
import MayaUI
import SwiftUI

struct AskBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var focused: Bool

    var body: some View {
        let palette = MayaPalette(colorScheme)
        @Bindable var model = model
        HStack(spacing: MayaSpace.s8) {
            Text("Ask Maya")
                .font(MayaType.caption)
                .foregroundStyle(palette.lotus)
            TextField("Ask about what is on screen", text: $model.omnibarQuery)
                .textFieldStyle(.plain)
                .font(MayaType.body)
                .foregroundStyle(palette.text)
                .focused($focused)
                .onSubmit { submit() }
                .accessibilityLabel("Ask Maya")
            Button("Ask") { submit() }
                .buttonStyle(LotusButtonStyle())
                .disabled(model.omnibarQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, MayaSpace.s16)
        .padding(.vertical, MayaSpace.s12)
        .frame(maxWidth: 560)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: MayaRadius.card, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: MayaRadius.card, style: .continuous)
                .stroke(palette.hairline, lineWidth: 1)
        )
        .padding(.bottom, MayaSpace.s12)
        .frame(maxWidth: .infinity)
    }

    private func submit() {
        let query = model.omnibarQuery
        model.omnibarQuery = ""
        model.showAsk(query: query)
    }
}
