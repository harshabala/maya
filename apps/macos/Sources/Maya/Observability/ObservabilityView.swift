import MayaKit
import MayaUI
import SwiftUI

/// What Maya can see right now: every signal the packs define, and what is known about each.
/// A number appears only through `ObservabilitySignal.reading`, so an unread signal shows a dash.
/// States are told apart by a glyph and a label, with colour as a hint only.
struct ObservabilityView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// nil means every state, grouped.
    @State private var filter: ObservabilityState?

    var body: some View {
        let palette = MayaPalette(colorScheme)
        ScrollView {
            VStack(alignment: .leading, spacing: MayaSpace.s20) {
                header(palette)
                content(palette)
            }
            .padding(.horizontal, MayaSpace.s24)
            .padding(.vertical, MayaSpace.s20)
            .frame(maxWidth: 1080, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .animation(MayaMotion.choose(MayaMotion.fade, reduceMotion: reduceMotion), value: filter)
        .animation(MayaMotion.choose(MayaMotion.fade, reduceMotion: reduceMotion), value: model.observabilityMap)
        .task(id: model.isConnected) {
            if model.isConnected { await model.refreshObservability() }
        }
    }

    // MARK: Header

    /// Info, never Ok. A not-received count is not a healthy transmit.
    private var notReceivedColor: Color {
        switch PlaneChrome.notReceivedTone {
        case "ok": return MayaPalette.ok
        case "watch": return MayaPalette.watch
        case "fault": return MayaPalette.fault
        default: return MayaPalette.info
        }
    }

    private func header(_ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: MayaSpace.s8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Observability")
                    .font(MayaType.title)
                    .foregroundStyle(palette.text)
                Spacer(minLength: MayaSpace.s16)
                if let map = model.observabilityMap {
                    let chrome = PlaneChrome(map: map)
                    StatusCapsule("Stage \(map.stage.number), \(map.stage.name)", color: MayaPalette.watch)
                        .fixedSize()
                        .help(map.stage.summary)
                    StatusCapsule(chrome.framesSent, color: notReceivedColor)
                        .fixedSize()
                        .help(chrome.framesSentHelp)
                }
            }
            Text("Every signal the knowledge packs define, and what has actually been read. A dash means nothing was read.")
                .font(MayaType.body)
                .foregroundStyle(palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Body states

    @ViewBuilder
    private func content(_ palette: MayaPalette) -> some View {
        if let error = model.observabilityError {
            Card {
                VStack(alignment: .leading, spacing: MayaSpace.s12) {
                    Text("The map could not be shown.")
                        .font(MayaType.headline)
                        .foregroundStyle(palette.text)
                    Text(error)
                        .font(MayaType.body)
                        .foregroundStyle(palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Try again") { Task { await model.refreshObservability() } }
                        .buttonStyle(LotusButtonStyle())
                }
                .padding(MayaSpace.s16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else if let map = model.observabilityMap {
            StateStrip(map: map, filter: $filter)
            Text(filter.map(\.explanation) ?? "All five states. Select one to see only those signals.")
                .font(MayaType.caption)
                .foregroundStyle(palette.faint)
            captureLine(map, palette)
            ForEach(map.packIssues, id: \.self) { issue in
                Text("Pack not loaded: \(issue)").font(MayaType.caption).foregroundStyle(MayaPalette.fault)
            }
            list(map, palette)
        } else if model.isConnected {
            VStack(spacing: MayaSpace.s8) {
                SkeletonBlock(height: 44, radius: MayaRadius.control)
                ForEach(0..<4, id: \.self) { _ in SkeletonBlock(height: 76, radius: MayaRadius.control) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading the observability map")
        } else {
            Card { EmptyState(reason: "Maya's service is not running, so nothing can be listed.") }
        }
    }

    private func captureLine(_ map: ObservabilityMap, _ palette: MayaPalette) -> some View {
        let text: String
        if let kind = map.capture.sourceKind {
            text = "Capture held: \(kind), \(map.capture.frameCount) frames."
        } else {
            text = "No capture is loaded, so no signal can have been seen."
        }
        return Text(text).font(MayaType.caption).foregroundStyle(palette.faint)
    }

    @ViewBuilder
    private func list(_ map: ObservabilityMap, _ palette: MayaPalette) -> some View {
        let states = filter.map { [$0] } ?? ObservabilityState.allCases
        let groups = states.map { state in (state, map.signals.filter { $0.state == state }) }
        let shown = groups.filter { !$0.1.isEmpty }
        if shown.isEmpty {
            Card { EmptyState(reason: "No signal is in this state.") }
        } else {
            Card {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.element.0) { gi, group in
                        if filter == nil {
                            GroupHeader(state: group.0, count: group.1.count)
                        }
                        ForEach(Array(group.1.enumerated()), id: \.element.id) { index, signal in
                            SignalRow(signal: signal, capture: map.capture)
                            if index < group.1.count - 1 || gi < shown.count - 1 {
                                Rectangle().fill(palette.hairline).frame(height: 1)
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - State strip (counts, filter and legend in one)

private struct StateStrip: View {
    let map: ObservabilityMap
    @Binding var filter: ObservabilityState?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        FlowRow(spacing: MayaSpace.s8) {
            chip(nil, glyph: "list.bullet", label: "All", count: map.signals.count, palette)
            ForEach(ObservabilityState.allCases, id: \.self) { state in
                chip(state, glyph: state.glyph, label: state.label, count: map.count(of: state), palette)
            }
        }
    }

    private func chip(_ state: ObservabilityState?, glyph: String, label: String, count: Int, _ palette: MayaPalette) -> some View {
        let selected = filter == state
        return Button {
            filter = state
        } label: {
            HStack(spacing: 6) {
                Image(systemName: glyph).font(.system(size: 11))
                Text(label).font(selected ? MayaType.bodyEmphasis : MayaType.body)
                Text("\(count)")
                    .font(MayaType.value(12))
                    .foregroundStyle(palette.faint)
                    .contentTransition(.numericText())
            }
            .foregroundStyle(selected ? palette.text : palette.muted)
            .padding(.horizontal, MayaSpace.s12)
            .frame(height: 28)
            .background(selected ? palette.lotusSoft : palette.raised.opacity(0.6), in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? palette.lotus.opacity(0.35) : palette.hairline, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(PressableButtonStyle())
        .help(state?.explanation ?? "Show every signal, grouped by state.")
        .accessibilityLabel("\(label), \(count)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Wraps chips onto as many lines as the width needs.
private struct FlowRow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        arrange(proposal.width ?? 800, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        let result = arrange(bounds.width, subviews)
        for (i, origin) in result.origins.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (size: CGSize, origins: [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        var origins: [CGPoint] = []
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0; y += rowHeight + spacing; rowHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxX = max(maxX, x - spacing)
        }
        return (CGSize(width: maxX, height: y + rowHeight), origins)
    }
}

// MARK: - Rows

private struct GroupHeader: View {
    let state: ObservabilityState
    let count: Int
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        HStack(spacing: 8) {
            Image(systemName: state.glyph).font(.system(size: 12)).foregroundStyle(palette.muted)
            Text(state.label).font(MayaType.headline).foregroundStyle(palette.text)
            Text("\(count)").font(MayaType.value(12)).foregroundStyle(palette.faint)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, MayaSpace.s12)
        .padding(.top, MayaSpace.s12)
        .padding(.bottom, MayaSpace.s4)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct SignalRow: View {
    let signal: ObservabilitySignal
    let capture: ObservabilityCapture
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let reading = signal.reading
        VStack(alignment: .leading, spacing: MayaSpace.s8) {
            HStack(alignment: .firstTextBaseline, spacing: MayaSpace.s8) {
                Text(signal.name).font(MayaType.bodyEmphasis).foregroundStyle(palette.text)
                Spacer(minLength: MayaSpace.s12)
                Text(reading.displayText)
                    .font(MayaType.value(15))
                    .foregroundStyle(reading.isAvailable ? palette.text : palette.faint)
                stateTag(palette)
            }
            facts(palette)
            Text(signal.reason)
                .font(MayaType.caption)
                .foregroundStyle(palette.faint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(MayaSpace.s12)
        .mayaHover(radius: 0)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(signal.name), \(signal.state.label)")
    }

    private func stateTag(_ palette: MayaPalette) -> some View {
        HStack(spacing: 5) {
            Image(systemName: signal.state.glyph).font(.system(size: 10, weight: .semibold))
            Text(signal.state.label).font(MayaType.caption)
        }
        .foregroundStyle(palette.muted)
        .padding(.horizontal, MayaSpace.s8)
        .padding(.vertical, 3)
        .background(palette.wash, in: Capsule())
        .help(signal.state.explanation)
    }

    /// Labelled facts, each a legend above its value, so nothing is a glued string.
    private func facts(_ palette: MayaPalette) -> some View {
        HStack(alignment: .top, spacing: MayaSpace.s24) {
            fact("Source", signal.source?.summary ?? "none", palette)
            fact("Update rate", rate, palette)
            fact("Last seen", lastSeen, palette)
            fact("Sensor", signal.sensorType ?? "not stated by the pack", palette)
            fact("Defined by", definedBy, palette)
        }
    }

    private func fact(_ label: String, _ value: String, _ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(MayaType.legend).foregroundStyle(palette.faint)
            Text(value).font(MayaType.caption).foregroundStyle(palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var rate: String {
        guard let r = signal.updateRateHz else { return Reading.placeholder }
        return "\(r.formatted(.number.precision(.fractionLength(1)))) Hz"
    }

    private var lastSeen: String {
        guard let last = signal.lastSeenNs, let end = capture.lastNs, end >= last else { return "never" }
        let ago = Double(end - last) / 1e9
        return "\(ago.formatted(.number.precision(.fractionLength(2)))) s before the end"
    }

    private var definedBy: String {
        guard let d = signal.definedBy else { return "no pack entry" }
        return "\(d.packId) \(d.identifier), \(d.verification ?? "verification not stated")"
    }
}
