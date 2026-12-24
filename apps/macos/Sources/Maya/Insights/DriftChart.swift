import MayaKit
import MayaUI
import SwiftUI

/// One sensor's trips against its own usual range, with the long-term trend drawn through them,
/// and below it the evidence adding up toward the point where Maya speaks. Both share the trip axis. Trips after `trip` are not drawn:
/// Maya had not seen them yet. Click or drag to go to a trip, or use the arrow keys.
struct DriftChart: View {
    let trace: SensorTrace
    @Binding var trip: Int
    @State private var hovered: Int?
    @FocusState private var focused: Bool
    @Environment(\.colorScheme) private var colorScheme

    private let gutter: CGFloat = 76
    private let trailing: CGFloat = 12
    private let valueHeight: CGFloat = 168
    private let evidenceHeight: CGFloat = 56
    /// Evidence is drawn to a little past the limit; beyond it only "past" matters.
    private let evidenceTop = 1.4

    private var first: Int { trace.points.first?.trip ?? 0 }
    private var last: Int { max(trace.lastTrip, first + 1) }
    private var seen: [SensorTrace.Point] { trace.points.filter { $0.trip <= trip } }
    /// Trips are close together over a long history, so they shrink to stay apart.
    private var dotRadius: CGFloat { trace.points.count > 90 ? 1.5 : 2.5 }
    private var domain: ClosedRange<Double> {
        let values = trace.points.map(\.median) + [trace.band.p5, trace.band.p95]
        let (low, high) = (values.min() ?? 0, values.max() ?? 1)
        let pad = max((high - low) * 0.12, (trace.band.p95 - trace.band.p5) * 0.5, 0.001)
        return (low - pad)...(high + pad)
    }

    var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(alignment: .leading, spacing: MayaSpace.s8) {
            readout(palette)
            plot(height: valueHeight, palette: palette, draw: drawValues) {
                let usual = y(trace.band.median, valueHeight)
                gutterLabel("Usual", at: usual - 7, palette)
                gutterLabel(trace.formatted(trace.band.median), at: usual + 7, palette)
            }
            plot(height: evidenceHeight, palette: palette, draw: drawEvidence) {
                gutterLabel("Speaks up", at: evidenceY(1), palette)
                gutterLabel("Evidence", at: evidenceHeight - 8, palette)
            }
            HStack {
                Text("Trip \(first)")
                Spacer()
                Text("Trip \(last)")
            }
            .font(MayaType.legend)
            .foregroundStyle(palette.faint)
            .padding(.leading, gutter)
            .padding(.trailing, trailing)
            legend(palette)
        }
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .padding(MayaSpace.s8)
        .overlay {
            RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous)
                .strokeBorder(palette.lotus, lineWidth: focused ? 2 : 0)
        }
        .padding(-MayaSpace.s8)
        .onKeyPress(.leftArrow) { step(-1) }
        .onKeyPress(.rightArrow) { step(1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(trace.signalName), \(trace.regime), trip by trip")
        .accessibilityValue(summary(trip))
        .accessibilityAdjustableAction { _ = step($0 == .increment ? 1 : -1) }
    }

    // MARK: Parts

    private func readout(_ palette: MayaPalette) -> some View {
        Text(summary(hovered ?? trip))
            .font(MayaType.caption)
            .monospacedDigit()
            .foregroundStyle(palette.muted)
            .lineLimit(1)
            .padding(.leading, gutter)
    }

    private func legend(_ palette: MayaPalette) -> some View {
        HStack(spacing: MayaSpace.s16) {
            key("Each trip") { Circle().fill(palette.faint).frame(width: 5, height: 5) }
            key("Long-term trend") { Capsule().fill(palette.text).frame(width: 16, height: 2) }
            key("Usual range") { RoundedRectangle(cornerRadius: 2).fill(palette.text.opacity(0.14)).frame(width: 16, height: 9) }
        }
        .font(MayaType.legend)
        .foregroundStyle(palette.muted)
        .padding(.leading, gutter)
    }

    private func key(_ text: String, @ViewBuilder mark: () -> some View) -> some View {
        HStack(spacing: 6) {
            mark()
            Text(text)
        }
    }

    private func summary(_ trip: Int) -> String {
        guard let point = trace.point(asOf: trip) else { return "" }
        let place = trace.band.contains(point.median) ? "Inside the usual range" : "Outside the usual range"
        return "Trip \(point.trip): \(trace.formatted(point.median)). Trend: \(trace.formatted(point.trend)). \(place)."
    }

    private func plot(
        height: CGFloat, palette: MayaPalette,
        draw: @escaping (GraphicsContext, CGSize, MayaPalette) -> Void,
        @ViewBuilder labels: () -> some View
    ) -> some View {
        HStack(spacing: 0) {
            ZStack(alignment: .topLeading) { labels() }
                .frame(width: gutter, height: height, alignment: .topLeading)
            GeometryReader { proxy in
                Canvas { context, size in draw(context, size, palette) }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                        focused = true
                        trip = tripAt(value.location.x, proxy.size.width)
                    })
                    .onContinuousHover { phase in
                        if case let .active(point) = phase {
                            // Trips Maya has not reached yet stay unread.
                            hovered = min(tripAt(point.x, proxy.size.width), trip)
                        } else {
                            hovered = nil
                        }
                    }
            }
            .frame(height: height)
            .padding(.trailing, trailing)
        }
    }

    private func gutterLabel(_ text: String, at y: CGFloat, _ palette: MayaPalette) -> some View {
        Text(text)
            .font(MayaType.legend)
            .foregroundStyle(palette.faint)
            .fixedSize()
            .offset(y: y - 7)
    }

    // MARK: Drawing

    private func drawValues(_ context: GraphicsContext, _ size: CGSize, _ palette: MayaPalette) {
        let top = y(trace.band.p95, size.height)
        let band = CGRect(x: 0, y: top, width: size.width, height: max(y(trace.band.p5, size.height) - top, 2))
        context.fill(Path(roundedRect: band, cornerRadius: 3), with: .color(palette.text.opacity(0.09)))
        drawEvents(context, size, palette, labelled: true)

        // The learning trips made the range, so none of them is marked as leaving it.
        for (index, point) in seen.enumerated() {
            let outside = index >= trace.baselineTrips && !trace.band.contains(point.median)
            dot(context, point, size, radius: dotRadius, color: outside ? palette.watch : palette.faint.opacity(0.7), ring: nil)
        }
        var line = Path()
        for (index, point) in seen.enumerated() {
            let at = CGPoint(x: x(point.trip, size.width), y: y(point.trend, size.height))
            if index == 0 { line.move(to: at) } else { line.addLine(to: at) }
        }
        context.stroke(line, with: .color(palette.text), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        if let point = trace.point(asOf: hovered ?? trip) {
            let outside = !trace.band.contains(point.median)
            crosshair(context, point.trip, size, palette)
            dot(context, point, size, radius: 5, color: outside ? palette.watch : palette.text, ring: palette.surface)
        }
    }

    private func drawEvidence(_ context: GraphicsContext, _ size: CGSize, _ palette: MayaPalette) {
        drawEvents(context, size, palette, labelled: false)
        let step = (size.width) / CGFloat(max(last - first, 1))
        let width = max(min(step - 2, 8), 2)
        for point in seen where point.evidence > 0 {
            let top = evidenceY(point.evidence)
            let bar = CGRect(x: x(point.trip, size.width) - width / 2, y: top, width: width, height: size.height - top)
            context.fill(
                Path(roundedRect: bar, cornerRadius: min(2, width / 2)),
                with: .color(point.evidence > 1 ? palette.watch.opacity(0.55) : palette.faint.opacity(0.7))
            )
        }
        var limit = Path()
        limit.move(to: CGPoint(x: 0, y: evidenceY(1)))
        limit.addLine(to: CGPoint(x: size.width, y: evidenceY(1)))
        context.stroke(limit, with: .color(palette.muted), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        var base = Path()
        base.move(to: CGPoint(x: 0, y: size.height - 0.5))
        base.addLine(to: CGPoint(x: size.width, y: size.height - 0.5))
        context.stroke(base, with: .color(palette.hairlineStrong), lineWidth: 1)
        crosshair(context, hovered ?? trip, size, palette)
    }

    /// A hairline at each turning point. The start of a drift is dated only once a watch is
    /// raised, so it appears together with the watch.
    private func drawEvents(_ context: GraphicsContext, _ size: CGSize, _ palette: MayaPalette, labelled: Bool) {
        var free: CGFloat = 0
        for event in trace.events where event.trip <= trip && event.kind != .onset {
            let at = x(event.trip, size.width)
            var mark = Path()
            mark.move(to: CGPoint(x: at, y: labelled ? 16 : 0))
            mark.addLine(to: CGPoint(x: at, y: size.height))
            context.stroke(mark, with: .color(palette.hairlineStrong), lineWidth: 1)
            guard labelled else { continue }
            let text = context.resolve(Text(label(event.kind)).font(MayaType.legend).foregroundStyle(palette.muted))
            let width = text.measure(in: size).width
            // Labels sit left of their line until that would run into the one before.
            let left = max(at - width / 2, free)
            let clamped = min(left, size.width - width)
            guard clamped >= free else { continue }
            context.draw(text, at: CGPoint(x: clamped, y: 0), anchor: .topLeading)
            free = clamped + width + 8
        }
    }

    private func label(_ kind: SensorTrace.Event.Kind) -> String {
        switch kind {
        case .learned: return "Learned"
        case .onset: return "Started"
        case .watch: return "Noticed"
        case .confirmed: return "Confirmed"
        case .dropped: return "Dropped"
        }
    }

    private func dot(
        _ context: GraphicsContext, _ point: SensorTrace.Point, _ size: CGSize,
        radius: CGFloat, color: Color, ring: Color?
    ) {
        let center = CGPoint(x: x(point.trip, size.width), y: y(point.median, size.height))
        func circle(_ r: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        }
        if let ring { context.fill(circle(radius + 2), with: .color(ring)) }
        context.fill(circle(radius), with: .color(color))
    }

    private func crosshair(_ context: GraphicsContext, _ trip: Int, _ size: CGSize, _ palette: MayaPalette) {
        let at = x(trip, size.width)
        var line = Path()
        line.move(to: CGPoint(x: at, y: 16))
        line.addLine(to: CGPoint(x: at, y: size.height))
        context.stroke(line, with: .color(palette.lotus.opacity(0.6)), lineWidth: 1)
    }

    // MARK: Scales

    private func x(_ trip: Int, _ width: CGFloat) -> CGFloat {
        let inset: CGFloat = 6
        return inset + CGFloat(trip - first) / CGFloat(last - first) * (width - inset * 2)
    }

    private func tripAt(_ x: CGFloat, _ width: CGFloat) -> Int {
        let share = (x - 6) / max(width - 12, 1)
        return min(max(first + Int((share * CGFloat(last - first)).rounded()), first), last)
    }

    /// The top 20 points are kept clear for the event labels.
    private func y(_ value: Double, _ height: CGFloat) -> CGFloat {
        let share = (value - domain.lowerBound) / (domain.upperBound - domain.lowerBound)
        return height - CGFloat(share) * (height - 20)
    }

    private func evidenceY(_ value: Double) -> CGFloat {
        evidenceHeight * (1 - CGFloat(min(value, evidenceTop) / evidenceTop))
    }

    private func step(_ by: Int) -> KeyPress.Result {
        trip = min(max(trip + by, first), last)
        return .handled
    }
}
