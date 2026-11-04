#if DEBUG
import MayaKit
import SwiftUI

private enum PreviewSamples {
    static let live = Reading(
        value: 14.2,
        unit: "V",
        provenance: .live,
        state: .ok
    )
    static let recorded = Reading(
        value: 91,
        unit: "°C",
        provenance: .recorded,
        observedAt: Date().addingTimeInterval(-3 * 3_600),
        state: .watch
    )
    static let learned = Reading(
        value: 12.4,
        unit: "V",
        provenance: .learned,
        state: .ok
    )
    static let reference = Reading(
        value: 500,
        unit: "kbps",
        provenance: .reference,
        state: .inactive
    )
    static let unavailable = Reading.unavailable("Not decoded yet: needs a vehicle signal pack", unit: "V")
    static let spark = [12.1, 12.4, 12.2, 12.8, 12.6, 13.0, 12.7]
}

private struct PreviewFrame<Content: View>: View {
    var scheme: ColorScheme
    @ViewBuilder var content: () -> Content
    var body: some View {
        content()
            .padding(MayaSpace.s16)
            .frame(maxWidth: 360, alignment: .leading)
            .background(MayaPalette(scheme).background)
            .environment(\.colorScheme, scheme)
            .environment(AppModel())
    }
}

struct ValueView_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            PreviewFrame(scheme: .dark) { ValueView(reading: PreviewSamples.live, label: "Battery voltage") }
            PreviewFrame(scheme: .dark) { ValueView(reading: PreviewSamples.unavailable, label: "Battery voltage") }
            PreviewFrame(scheme: .dark) { SkeletonBlock(height: 48) }
            PreviewFrame(scheme: .light) { ValueView(reading: PreviewSamples.recorded, label: "Coolant") }
            PreviewFrame(scheme: .light) { ValueView(reading: PreviewSamples.learned, label: "Resting voltage") }
            PreviewFrame(scheme: .light) { ValueView(reading: PreviewSamples.reference, label: "Bus bitrate") }
        }
    }
}

struct Card_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            PreviewFrame(scheme: .dark) {
                Card { ValueView(reading: PreviewSamples.live, label: "Battery voltage").padding(MayaSpace.s16) }
            }
            PreviewFrame(scheme: .light) {
                Card { ValueView(reading: PreviewSamples.unavailable, label: "Oil temperature").padding(MayaSpace.s16) }
            }
            PreviewFrame(scheme: .dark) { Card { SkeletonBlock().padding(MayaSpace.s16) } }
        }
    }
}

struct SectionHeader_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            PreviewFrame(scheme: .dark) { SectionHeader("Hardware specification", systemImage: "list.bullet") }
            PreviewFrame(scheme: .light) { SectionHeader("Controller topology") }
        }
    }
}

struct RangeBar_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            PreviewFrame(scheme: .dark) {
                RangeBar(
                    reading: PreviewSamples.live,
                    label: "Battery voltage",
                    oem: RangeBand(low: 12.0, high: 14.8),
                    personal: RangeBand(low: 12.4, high: 12.8)
                )
            }
            PreviewFrame(scheme: .light) {
                RangeBar(reading: PreviewSamples.unavailable, label: "Oil temperature")
            }
            PreviewFrame(scheme: .dark) { SkeletonBlock(height: 28) }
        }
    }
}

struct Sparkline_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            PreviewFrame(scheme: .dark) { Sparkline(values: PreviewSamples.spark).frame(height: 48) }
            PreviewFrame(scheme: .light) { Sparkline(values: []).frame(height: 48) }
            PreviewFrame(scheme: .dark) { SkeletonBlock(height: 48) }
        }
    }
}

struct StateChip_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            PreviewFrame(scheme: .dark) { HStack { StateChip(.ok); StateChip(.watch); StateChip(.fault) } }
            PreviewFrame(scheme: .light) { HStack { StateChip(.unknown); StateChip(.inactive) } }
            PreviewFrame(scheme: .dark) { SkeletonBlock(height: 24) }
        }
    }
}

struct KVRow_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            PreviewFrame(scheme: .dark) { KVRow(label: "Platform", value: "MQB (Chassis 5E)") }
            PreviewFrame(scheme: .light) { KVRow(label: "Bus bitrate", reading: PreviewSamples.unavailable) }
            PreviewFrame(scheme: .dark) { SkeletonBlock() }
        }
    }
}

struct EmptyState_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            PreviewFrame(scheme: .dark) { EmptyState(reason: "Not connected") }
            PreviewFrame(scheme: .light) { EmptyState(reason: "No diagnostic events recorded.", actionTitle: "Load replay", action: {}) }
            PreviewFrame(scheme: .dark) { SkeletonBlock(height: 40) }
        }
    }
}

struct SegmentedPill_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            PreviewFrame(scheme: .dark) { SegmentedPillPreview(scheme: .dark) }
            PreviewFrame(scheme: .light) { SegmentedPillPreview(scheme: .light) }
        }
    }
}

private struct SegmentedPillPreview: View {
    var scheme: ColorScheme
    @State private var selection = "RX"
    var body: some View {
        SegmentedPill(["ALL", "RX", "TX"], selection: $selection) { $0 }
            .environment(\.colorScheme, scheme)
    }
}

public struct ComponentGallery: View {
    public init() {}
    public var body: some View {
        HStack(alignment: .top, spacing: MayaSpace.s24) {
            galleryColumn(.dark)
            galleryColumn(.light)
        }
        .padding(MayaSpace.s24)
    }

    private func galleryColumn(_ scheme: ColorScheme) -> some View {
        VStack(alignment: .leading, spacing: MayaSpace.s16) {
            Text(scheme == .dark ? "Dark" : "Light")
                .font(MayaType.headline)
                .foregroundStyle(MayaPalette(scheme).text)
            ValueView(reading: PreviewSamples.live, label: "Live")
            ValueView(reading: PreviewSamples.recorded, label: "Recorded")
            ValueView(reading: PreviewSamples.learned, label: "Learned")
            ValueView(reading: PreviewSamples.reference, label: "Reference")
            ValueView(reading: PreviewSamples.unavailable, label: "Unavailable")
            Card { ValueView(reading: PreviewSamples.live, label: "Card").padding(MayaSpace.s16) }
            SectionHeader("Section header", subtitle: "Sentence case", systemImage: "leaf")
            RangeBar(
                reading: PreviewSamples.live,
                label: "Range with bands",
                oem: RangeBand(low: 11, high: 15),
                personal: RangeBand(low: 12.2, high: 12.8)
            )
            RangeBar(reading: PreviewSamples.unavailable, label: "Range without bands")
            Sparkline(values: PreviewSamples.spark).frame(height: 40)
            Sparkline(values: []).frame(height: 24)
            HStack { StateChip(.ok); StateChip(.watch); StateChip(.fault); StateChip(.unknown) }
            KVRow(label: "Reference row", value: "Passive CAN observation")
            KVRow(label: "Reading row", reading: PreviewSamples.unavailable)
            EmptyState(reason: "Nothing recorded yet.")
            SkeletonBlock(height: 20)
            SegmentedPillPreview(scheme: scheme)
        }
        .padding(MayaSpace.s16)
        .frame(width: 420, alignment: .leading)
        .background(MayaPalette(scheme).background)
        .environment(\.colorScheme, scheme)
        .environment(AppModel())
    }
}
#endif
