import MayaKit
import MayaUI
import SwiftUI

/// Quiet footer: traffic, the open stage, frames not received, and the listen-only lock.
/// Nothing here truncates at the smallest window: the safety words must always be readable.
/// The source is named in the toolbar.
struct StatusBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        HStack(spacing: MayaSpace.s16) {
            item("RX", model.rxRate.isAvailable ? model.rxRate.displayText : Reading.placeholder)
            item("Load", model.busLoad.isAvailable ? model.busLoad.displayText : Reading.placeholder)
            stageAndNotReceived(palette)
            Spacer(minLength: MayaSpace.s8)
            HStack(spacing: 5) {
                Icon(.lockSimple, size: MayaIconSize.small)
                Text("Listen-only")
            }
            .fixedSize()
            .foregroundStyle(palette.muted)
            .help("Maya cannot transmit. The transmit path is compiled out of Maya's service.")
            .accessibilityLabel("Listen-only. Maya cannot transmit.")
        }
        .font(MayaType.caption)
        .monospacedDigit()
        .lineLimit(1)
        .frame(height: 28)
        .padding(.horizontal, MayaSpace.s16)
        .background(palette.chrome)
        .overlay(alignment: .top) {
            Rule()
        }
    }

    private func stageAndNotReceived(_ palette: MayaPalette) -> some View {
        let chrome = PlaneChrome(map: model.isConnected ? model.observabilityMap : nil)
        return HStack(spacing: MayaSpace.s16) {
            Text(chrome.stage)
                .help(chrome.stageHelp)
                .accessibilityLabel(chrome.stage)
            Text(chrome.framesSent)
                .help(chrome.framesSentHelp)
                .accessibilityLabel(chrome.framesSent)
        }
        .foregroundStyle(palette.muted)
        .fixedSize()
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
