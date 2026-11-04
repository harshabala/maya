import MayaKit
import SwiftUI

/// Renders one `Reading`. It does not accept a raw string value.
public struct ValueView: View {
    public enum Scale {
        case tile
        case inline
        var size: CGFloat { self == .tile ? 22 : 13 }
    }

    private let reading: Reading
    private let label: String
    private let scale: Scale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(AppModel.self) private var model

    public init(reading: Reading, label: String, scale: Scale = .tile) {
        self.reading = reading
        self.label = label
        self.scale = scale
    }

    public var body: some View {
        let palette = MayaPalette(colorScheme)
        Button {
            model.inspect(label: label, reading: reading)
        } label: {
            VStack(alignment: .leading, spacing: MayaSpace.s4) {
                Text(label)
                    .font(MayaType.caption)
                    .foregroundStyle(palette.muted)
                valueLine(palette)
                if reading.provenance == .unavailable {
                    Text(reading.unavailableReason ?? "No data source")
                        .font(MayaType.caption)
                        .foregroundStyle(palette.faint)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(reading.accessibilityText(label: label))
        .accessibilityHint("Opens the inspector")
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private func valueLine(_ palette: MayaPalette) -> some View {
        let font = MayaType.value(scale.size)
        switch reading.provenance {
        case .unavailable:
            Text(Reading.placeholder)
                .font(font)
                .foregroundStyle(palette.faint)
        case .live:
            HStack(spacing: MayaSpace.s8) {
                Text(reading.displayText)
                    .font(font)
                    .foregroundStyle(palette.text)
                Circle()
                    .fill(palette.text)
                    .frame(width: 4, height: 4)
                    .accessibilityHidden(true)
            }
        case .recorded:
            HStack(alignment: .firstTextBaseline, spacing: MayaSpace.s4) {
                Text(reading.displayText)
                    .font(font)
                    .foregroundStyle(palette.text)
                if let age = RecordedAge.suffix(from: reading.observedAt) {
                    Text(age)
                        .font(MayaType.caption)
                        .foregroundStyle(palette.faint)
                }
            }
        case .learned:
            Text(reading.displayText)
                .font(font)
                .foregroundStyle(palette.text)
                .underline(true, pattern: .dash, color: palette.muted)
        case .reference:
            Text(reading.displayText)
                .font(font)
                .foregroundStyle(palette.muted)
        }
    }
}
