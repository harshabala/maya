import MayaKit
import MayaUI
import SwiftUI

struct StatusBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        HStack(spacing: MayaSpace.s12) {
            Text("Source: \(model.sourceLabel)")
                .lineLimit(1)
            Text("·")
            Text(statusReading("RX", model.rxRate))
                .lineLimit(1)
            Text("·")
            Text(statusReading("Load", model.busLoad))
                .lineLimit(1)
            Spacer(minLength: MayaSpace.s8)
            Text("Zero-Transmit Interlock Active")
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .font(MayaType.code)
        .foregroundStyle(palette.faint)
        .frame(height: 24)
        .padding(.horizontal, MayaSpace.s16)
        .background(palette.background)
        .overlay(alignment: .top) {
            Rectangle().fill(palette.hairline).frame(height: 1)
        }
    }

    private func statusReading(_ label: String, _ reading: Reading) -> String {
        if reading.isAvailable {
            return "\(label) \(reading.displayText)"
        }
        let reason = reading.unavailableReason ?? "unavailable"
        return "\(label) \(Reading.placeholder) (\(reason))"
    }
}
