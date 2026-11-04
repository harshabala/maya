import MayaKit
import MayaUI
import SwiftUI

struct CoreOfflineView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(alignment: .leading, spacing: MayaSpace.s16) {
            Text("Core offline")
                .font(MayaType.title)
                .foregroundStyle(palette.text)
            Text(model.lastError ?? "Maya cannot reach maya-daemon, so there is no profile and no fixture to read.")
                .font(MayaType.body)
                .foregroundStyle(palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            Button("Retry") {
                Task { await model.connectAutomatically() }
            }
            .buttonStyle(LotusButtonStyle())
            .accessibilityLabel("Retry connecting to the core")
        }
        .padding(MayaSpace.s32)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.background)
    }
}

struct NotConnectedCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Card {
            EmptyState(
                reason: "Not connected. No adapter is attached and no fixture is loaded. Load a replay to see frames.",
                actionTitle: "Load fixture…",
                action: { model.palettePresented = true }
            )
        }
    }
}
