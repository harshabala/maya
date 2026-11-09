import MayaKit
import MayaUI
import SwiftUI

/// Quiet footer: where the data comes from, two traffic figures, and the listen-only lock.
struct StatusBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        HStack(spacing: MayaSpace.s16) {
            item("Source", model.loadedFixtureName ?? model.connectionPillLabel)
            item("RX", model.rxRate.isAvailable ? model.rxRate.displayText : Reading.placeholder)
            item("Load", model.busLoad.isAvailable ? model.busLoad.displayText : Reading.placeholder)
            Spacer(minLength: MayaSpace.s8)
            HStack(spacing: 5) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 9, weight: .semibold))
                Text("Listen-only")
            }
            .foregroundStyle(palette.muted)
            .help("Maya cannot transmit. The transmit path is compiled out of Maya's service.")
            .accessibilityLabel("Listen-only. Maya cannot transmit.")
        }
        .font(MayaType.caption)
        .monospacedDigit()
        .lineLimit(1)
        .frame(height: 26)
        .padding(.horizontal, MayaSpace.s16)
        .background(palette.background)
        .overlay(alignment: .top) {
            Rectangle().fill(palette.hairline).frame(height: 1)
        }
    }

    private func item(_ label: String, _ value: String) -> some View {
        let palette = MayaPalette(colorScheme)
        return HStack(spacing: 5) {
            Text(label).foregroundStyle(palette.faint)
            Text(value).foregroundStyle(palette.muted)
        }
        .fixedSize()
    }
}
