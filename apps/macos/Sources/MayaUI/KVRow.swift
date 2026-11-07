import MayaKit
import SwiftUI

public struct KVRow: View {
    private let label: String
    private let text: String?
    private let reading: Reading?
    private let compact: Bool
    private let key: ReadingKey?
    private let showsReason: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.inspectReading) private var inspectReading
    @Environment(\.inspectKey) private var inspectKey

    public init(label: String, value: String, compact: Bool = false) {
        self.label = label
        self.text = value
        self.reading = nil
        self.compact = compact
        self.key = nil
        self.showsReason = true
    }

    /// `showsReason: false` when a parent panel states the shared unavailable reason once.
    public init(label: String, reading: Reading, compact: Bool = false, key: ReadingKey? = nil, showsReason: Bool = true) {
        self.label = label
        self.text = nil
        self.reading = reading
        self.compact = compact
        self.key = key
        self.showsReason = showsReason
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
                    if let key {
                        inspectKey(key, label)
                    } else {
                        inspectReading(label, reading)
                    }
                } label: {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(reading.displayText)
                            .font(reading.value != nil ? MayaType.value(13) : MayaType.body)
                            .foregroundStyle(reading.isAvailable ? palette.text : palette.faint)
                            .multilineTextAlignment(.trailing)
                            .contentTransition(.numericText())
                        if showsReason, !reading.isAvailable, let reason = reading.unavailableReason {
                            Text(reason)
                                .font(MayaType.caption)
                                .foregroundStyle(palette.faint)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, MayaSpace.s4)
                .padding(.vertical, 2)
                .mayaHover(radius: 6)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(reading.accessibilityText(label: label))
                .accessibilityHint("Opens the inspector")
            } else if let text {
                Text(text)
                    .font(compact ? MayaType.caption : MayaType.body)
                    .foregroundStyle(palette.text)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(compact ? 2 : nil)
            }
        }
        .padding(.horizontal, compact ? MayaSpace.s4 : MayaSpace.s12)
        .padding(.vertical, compact ? MayaSpace.s4 : 7)
    }
}
