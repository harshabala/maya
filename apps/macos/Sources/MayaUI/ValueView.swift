import MayaKit
import SwiftUI

/// Renders one `Reading` as an instrument readout. It does not accept a raw string value.
/// The numeral and its unit are set separately, and provenance is always visible:
/// a live dot, a recorded age, a dashed underline for learned, muted for reference,
/// and an em dash plus the reason when nothing trustworthy exists (PRD §3).
public struct ValueView: View {
    public enum Scale {
        case hero
        case tile
        case inline
        var size: CGFloat {
            switch self {
            case .hero: return 40
            case .tile: return 26
            case .inline: return 13
            }
        }
    }

    private let reading: Reading
    private let label: String
    private let scale: Scale
    private let key: ReadingKey?
    private let showsReason: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.inspectReading) private var inspectReading
    @Environment(\.inspectKey) private var inspectKey

    /// `showsReason: false` hides the unavailable reason when a parent states it once for a group.
    public init(reading: Reading, label: String, scale: Scale = .tile, key: ReadingKey? = nil, showsReason: Bool = true) {
        self.reading = reading
        self.label = label
        self.scale = scale
        self.key = key
        self.showsReason = showsReason
    }

    public var body: some View {
        let palette = MayaPalette(colorScheme)
        Button {
            if let key {
                inspectKey(key, label)
            } else {
                inspectReading(label, reading)
            }
        } label: {
            VStack(alignment: .leading, spacing: scale == .inline ? 2 : MayaSpace.s4) {
                Text(label)
                    .font(MayaType.legend)
                    .tracking(0.2)
                    .foregroundStyle(palette.muted)
                    .lineLimit(1)
                valueLine(palette)
                if scale != .inline {
                    provenanceLine(palette)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(reading.accessibilityText(label: label))
        .accessibilityHint("Opens the inspector")
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private func valueLine(_ palette: MayaPalette) -> some View {
        let size = scale.size
        if !reading.isAvailable {
            Text(Reading.placeholder)
                .font(MayaType.value(size))
                .foregroundStyle(palette.faint)
        } else if reading.value == nil {
            // Text readings (a fixture name, an engine code) are words, not numerals.
            Text(reading.displayValue)
                .font(scale == .inline ? MayaType.body : (scale == .hero ? MayaType.title : MayaType.headline))
                .foregroundStyle(reading.provenance == .reference ? palette.muted : palette.text)
                .lineLimit(2)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(reading.displayValue)
                    .font(MayaType.value(size))
                    .foregroundStyle(reading.provenance == .reference ? palette.muted : palette.text)
                    .contentTransition(.numericText())
                    .underline(reading.provenance == .learned, pattern: .dash, color: palette.muted)
                if let unit = reading.unit, !unit.isEmpty {
                    Text(unit)
                        .font(MayaType.unit(size))
                        .foregroundStyle(palette.muted)
                }
                if reading.provenance == .live {
                    Circle()
                        .fill(MayaPalette.ok)
                        .frame(width: 5, height: 5)
                        .shadow(color: MayaPalette.ok.opacity(0.8), radius: 3)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] + size * 0.3 }
                        .accessibilityHidden(true)
                }
            }
        }
    }

    @ViewBuilder
    private func provenanceLine(_ palette: MayaPalette) -> some View {
        if !reading.isAvailable {
            if showsReason {
                Text(reading.unavailableReason ?? "No data source")
                    .font(MayaType.caption)
                    .foregroundStyle(palette.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            HStack(spacing: MayaSpace.s4) {
                Text(reading.provenance.label)
                if let age = RecordedAge.suffix(from: reading.observedAt) {
                    Text(age)
                }
            }
            .lineLimit(1)
            .fixedSize()
            .font(MayaType.caption)
            .foregroundStyle(palette.faint)
        }
    }
}

public extension Provenance {
    /// Sentence-case name shown under a readout and in the Inspector.
    var label: String {
        switch self {
        case .live: return "Live"
        case .recorded: return "Recorded"
        case .replay: return "From replay"
        case .learned: return "Learned"
        case .reference: return "Reference"
        case .unavailable: return "Unavailable"
        }
    }
}
