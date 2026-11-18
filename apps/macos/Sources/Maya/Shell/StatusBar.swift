import MayaKit
import MayaUI
import SwiftUI

/// Quiet footer: source, traffic, the open stage, frames sent, and the listen-only lock.
struct StatusBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        HStack(spacing: MayaSpace.s16) {
            item("Source", model.loadedFixtureName ?? model.connectionPillLabel)
            item("RX", model.rxRate.isAvailable ? model.rxRate.displayText : Reading.placeholder)
            item("Load", model.busLoad.isAvailable ? model.busLoad.displayText : Reading.placeholder)
            stageAndTransmit(palette)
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

    private func stageAndTransmit(_ palette: MayaPalette) -> some View {
        let chrome = PlaneChrome(map: model.isConnected ? model.observabilityMap : nil)
        return HStack(spacing: MayaSpace.s16) {
            Text(chrome.stage)
                .foregroundStyle(palette.muted)
                .help(chrome.stageHelp)
                .accessibilityLabel(chrome.stage)
            Text(chrome.framesSent)
                .foregroundStyle(palette.muted)
                .help(chrome.framesSentHelp)
                .accessibilityLabel(chrome.framesSent)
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
