import MayaKit
import SwiftUI

/// Every held frame as a tick on its arbitration ID's lane, on one shared time axis.
/// It draws only what was received: no interpolation, no decoded meaning.
public struct BusTrace: View {
    private let lanes: [BusLane]
    /// What the frames came from. The sweep plays once per new source, never on updates.
    private let source: String?
    @State private var reveal: CGFloat
    @State private var hovered: String?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(lanes: [BusLane], source: String? = nil) {
        self.lanes = lanes
        self.source = source
        // Start drawn unless this source has not been swept yet, so revisits never blink.
        let fresh = source.map { !MomentLedger.hasPlayed("trace.\($0)") } ?? false
        _reveal = State(initialValue: fresh ? 0 : 1)
    }

    private let laneHeight: CGFloat = 22
    private let gutter: CGFloat = 64
    private let countWidth: CGFloat = 72

    public var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(spacing: 0) {
            ForEach(lanes) { lane in
                laneRow(lane, palette: palette)
            }
            HStack {
                Text("First frame")
                Spacer()
                Text("Last frame")
            }
            .font(MayaType.caption)
            .foregroundStyle(palette.faint)
            .padding(.leading, gutter)
            .padding(.trailing, countWidth)
            .padding(.top, MayaSpace.s8)
        }
        .onAppear { sweep() }
        .onChange(of: source) { _, _ in sweep() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    private func laneRow(_ lane: BusLane, palette: MayaPalette) -> some View {
        let isHovered = hovered == lane.id
        let dimmed = hovered != nil && !isHovered
        return HStack(spacing: 0) {
            Text(lane.id)
                .font(MayaType.code)
                .foregroundStyle(isHovered ? palette.text : palette.muted)
                .frame(width: gutter, alignment: .leading)
            Canvas { context, size in
                let mid = size.height / 2
                var track = Path()
                track.move(to: CGPoint(x: 0, y: mid))
                track.addLine(to: CGPoint(x: size.width, y: mid))
                context.stroke(track, with: .color(palette.hairline), lineWidth: 1)
                let tickHeight = size.height * 0.62
                var ticks = Path()
                for offset in lane.offsets {
                    let x = min(max(offset * size.width, 1.5), size.width - 1.5)
                    let rect = CGRect(x: x - 1.25, y: mid - tickHeight / 2, width: 2.5, height: tickHeight)
                    ticks.addPath(Path(roundedRect: rect, cornerRadius: 1.25))
                }
                var glow = context
                glow.addFilter(.blur(radius: 3))
                glow.fill(ticks, with: .color(palette.text.opacity(colorScheme == .dark ? 0.35 : 0.15)))
                context.fill(ticks, with: .color(palette.text.opacity(isHovered ? 1 : 0.85)))
            }
            .frame(height: laneHeight)
            // A mask animates where a Canvas cannot: the trace sweeps in left to right.
            .mask(alignment: .leading) {
                Rectangle().scaleEffect(x: reveal, y: 1, anchor: .leading)
            }
            Text(lane.count == 1 ? "1 frame" : "\(lane.count) frames")
                .font(MayaType.caption)
                .monospacedDigit()
                .foregroundStyle(isHovered ? palette.muted : palette.faint)
                .frame(width: countWidth, alignment: .trailing)
        }
        .opacity(dimmed ? 0.45 : 1)
        .contentShape(Rectangle())
        .onHover { inside in
            withAnimation(MayaMotion.choose(MayaMotion.hover, reduceMotion: reduceMotion)) {
                hovered = inside ? lane.id : (hovered == lane.id ? nil : hovered)
            }
        }
    }

    private func sweep() {
        guard let source, MomentLedger.claim("trace.\(source)"), !reduceMotion else {
            reveal = 1
            return
        }
        reveal = 0
        withAnimation(MayaMotion.curve(0.8)) { reveal = 1 }
    }

    private var accessibilitySummary: String {
        let frames = lanes.reduce(0) { $0 + $1.count }
        return "Bus trace, \(lanes.count) identifiers, \(frames) frames"
    }
}
