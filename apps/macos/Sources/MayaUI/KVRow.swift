import MayaKit
import SwiftUI

public struct KVRow: View {
    private let label: String
    private let text: String?
    private let reading: Reading?
    private let compact: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(AppModel.self) private var model

    public init(label: String, value: String, compact: Bool = false) {
        self.label = label
        self.text = value
        self.reading = nil
        self.compact = compact
    }

    public init(label: String, reading: Reading, compact: Bool = false) {
        self.label = label
        self.text = nil
        self.reading = reading
        self.compact = compact
    }

    public var body: some View {
        let palette = MayaPalette(colorScheme)
        HStack(alignment: .firstTextBaseline, spacing: MayaSpace.s12) {
            Text(label)
                .font(compact ? MayaType.caption : MayaType.body)
                .foregroundStyle(palette.muted)
            Spacer(minLength: MayaSpace.s8)
            if let reading {
                Button {
                    model.inspect(label: label, reading: reading)
                } label: {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(reading.displayText)
                            .font(MayaType.code.monospacedDigit())
                            .foregroundStyle(reading.isAvailable ? palette.text : palette.faint)
                        if !reading.isAvailable, let reason = reading.unavailableReason {
                            Text(reason)
                                .font(MayaType.caption)
                                .foregroundStyle(palette.faint)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(reading.accessibilityText(label: label))
                .accessibilityHint("Opens the inspector")
            } else if let text {
                Text(text)
                    .font(compact ? MayaType.caption : MayaType.code)
                    .foregroundStyle(palette.text)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(compact ? 2 : nil)
            }
        }
        .padding(.horizontal, compact ? MayaSpace.s4 : MayaSpace.s12)
        .padding(.vertical, compact ? MayaSpace.s4 : MayaSpace.s8)
    }
}
