import MayaKit
import MayaUI
import SwiftUI

/// What Maya can see right now: every signal the packs define, and what is known about each.
/// A number appears only through `ObservabilitySignal.reading`, so an unread signal shows a dash.
struct ObservabilityView: View {
    enum Filter: Hashable { case all, available, needsRequest }

    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @State private var filter: Filter = .all

    var body: some View {
        let palette = MayaPalette(colorScheme)
        ScrollView {
            VStack(alignment: .leading, spacing: MayaSpace.s20) {
                VStack(alignment: .leading, spacing: MayaSpace.s8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Observability")
                            .font(MayaType.title)
                            .foregroundStyle(palette.text)
                        Spacer(minLength: MayaSpace.s16)
                        if let map = model.observabilityMap {
                            StatusCapsule("Stage \(map.stage.number), \(map.stage.name)", color: MayaPalette.watch)
                                .fixedSize()
                                .help(map.stage.summary)
                            StatusCapsule("Frames sent: \(map.framesSent)", color: MayaPalette.ok)
                                .fixedSize()
                                .help("Frames in the capture that Maya did not receive. Counted from the capture, not assumed.")
                        }
                    }
                    Text("Every signal the knowledge packs define, and what has actually been read. A dash means nothing was read.")
                        .font(MayaType.body)
                        .foregroundStyle(palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let map = model.observabilityMap {
                    SegmentedPill([Filter.all, .available, .needsRequest], selection: $filter) {
                        switch $0 {
                        case .all: return "All"
                        case .available: return "Decoded"
                        case .needsRequest: return "Needs request"
                        }
                    }
                    .frame(width: 380)
                    captureLine(map, palette)
                    ForEach(map.packIssues, id: \.self) { issue in
                        Text("Pack not loaded: \(issue)").font(MayaType.caption).foregroundStyle(MayaPalette.fault)
                    }
                    Card {
                        VStack(spacing: 0) {
                            let rows = filtered(map)
                            if rows.isEmpty {
                                EmptyState(reason: "No signal matches this filter.")
                            }
                            ForEach(Array(rows.enumerated()), id: \.element.id) { index, signal in
                                SignalRow(signal: signal, capture: map.capture)
                                if index < rows.count - 1 {
                                    Rectangle().fill(palette.hairline).frame(height: 1)
                                }
                            }
                        }
                    }
                } else if model.isConnected {
                    SkeletonBlock(height: 200, radius: MayaRadius.card)
                } else {
                    Card { EmptyState(reason: "Maya's service is not running, so nothing can be listed.") }
                }
            }
            .padding(.horizontal, MayaSpace.s24)
            .padding(.vertical, MayaSpace.s20)
            .frame(maxWidth: 1080, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .task(id: model.isConnected) {
            if model.isConnected { await model.refreshObservability() }
        }
    }

    private func filtered(_ map: ObservabilityMap) -> [ObservabilitySignal] {
        switch filter {
        case .all: return map.signals
        case .available: return map.signals.filter { $0.state.isDecoded }
        case .needsRequest: return map.signals.filter { $0.state == .needsReadRequest }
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
}

private struct SignalRow: View {
    let signal: ObservabilitySignal
    let capture: ObservabilityCapture
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let reading = signal.reading
        VStack(alignment: .leading, spacing: MayaSpace.s4) {
            HStack(alignment: .firstTextBaseline) {
                Text(signal.name).font(MayaType.bodyEmphasis).foregroundStyle(palette.text)
                Spacer(minLength: MayaSpace.s12)
                Text(reading.displayText).font(MayaType.code).foregroundStyle(reading.isAvailable ? palette.text : palette.faint)
                StatusCapsule(signal.state.label, color: color(signal.state)).fixedSize()
            }
            Text(detail).font(MayaType.caption).foregroundStyle(palette.muted)
            Text(signal.reason).font(MayaType.caption).foregroundStyle(palette.faint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(MayaSpace.s12)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(signal.name), \(signal.state.label)")
    }

    private var detail: String {
        var parts: [String] = []
        parts.append(signal.source?.summary ?? "no source")
        if let rate = signal.updateRateHz { parts.append("\(rate.formatted(.number.precision(.fractionLength(1)))) Hz") } else { parts.append("rate unknown") }
        if let last = signal.lastSeenNs, let end = capture.lastNs, end >= last {
            let ago = Double(end - last) / 1e9
            parts.append("last seen \(ago.formatted(.number.precision(.fractionLength(2)))) s before the capture ended")
        } else {
            parts.append("never seen")
        }
        parts.append(signal.sensorType.map { "sensor \($0)" } ?? "sensor type not stated by the pack")
        if let d = signal.definedBy {
            parts.append("\(d.packId) \(d.packVersion) \(d.identifier), \(d.verification ?? "verification not stated")")
        } else {
            parts.append("no pack entry")
        }
        return parts.joined(separator: "  ·  ")
    }

    private func color(_ s: ObservabilityState) -> Color {
        switch s {
        case .decodedLive, .decodedFromRecording: return MayaPalette.ok
        case .needsReadRequest, .definedNotSeen: return MayaPalette.watch
        case .notInPack: return MayaPalette.info
        }
    }
}
