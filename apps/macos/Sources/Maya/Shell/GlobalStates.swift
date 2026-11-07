import MayaKit
import MayaUI
import SwiftUI

/// The daemon is not running. Maya is dimmed, says why in its own words, and offers one action.
struct CoreOfflineView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(spacing: MayaSpace.s16) {
            LotusGlyph(size: 44, mood: model.ipcState == .connecting ? .working : .absent)
                .padding(.bottom, MayaSpace.s8)
            Text(model.ipcState == .connecting ? "Starting the core" : "Core offline")
                .font(MayaType.title)
                .foregroundStyle(palette.text)
            Text(model.statusLine)
                .font(MayaType.body)
                .foregroundStyle(palette.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            if let detail = model.lastError {
                Text(detail)
                    .font(MayaType.code)
                    .foregroundStyle(palette.faint)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
                    .textSelection(.enabled)
            }
            Button("Try again") {
                Task { await model.connectAutomatically() }
            }
            .buttonStyle(LotusButtonStyle())
            .padding(.top, MayaSpace.s8)
            .disabled(model.ipcState == .connecting)
            .accessibilityLabel("Retry connecting to the core")
        }
        .padding(MayaSpace.s32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Core is up but nothing is loaded. A slim banner on every page except Home.
struct NotConnectedCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        HStack(spacing: MayaSpace.s12) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: 13))
                .foregroundStyle(palette.muted)
            VStack(alignment: .leading, spacing: 1) {
                Text("Not connected")
                    .font(MayaType.bodyEmphasis)
                    .foregroundStyle(palette.text)
                Text("No adapter is attached and no recording is loaded.")
                    .font(MayaType.caption)
                    .foregroundStyle(palette.muted)
            }
            Spacer()
            Button("Load replay…") {
                model.paletteQuery = "fixture"
                model.palettePresented = true
            }
            .buttonStyle(LotusButtonStyle())
        }
        .padding(.horizontal, MayaSpace.s16)
        .padding(.vertical, MayaSpace.s12)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: MayaRadius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: MayaRadius.card, style: .continuous).strokeBorder(palette.hairline, lineWidth: 1))
    }
}
