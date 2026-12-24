import MayaKit
import MayaUI
import SwiftUI

/// What Maya can see right now: every signal the packs define, and what is known about each.
/// A number appears only through `ObservabilitySignal.reading`, so an unread signal shows a dash.
/// States are told apart by an icon and words, never by colour.
struct ObservabilityView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// nil means every state, grouped.
    @State private var filter: ObservabilityState?

    var body: some View {
        Page(
            item: .observability,
            subtitle: "Every signal the knowledge packs define, and what has actually been read. A dash means nothing was read."
        ) {
            content(MayaPalette(colorScheme))
        }
        .animation(MayaMotion.choose(MayaMotion.fade, reduceMotion: reduceMotion), value: filter)
        .animation(MayaMotion.choose(MayaMotion.fade, reduceMotion: reduceMotion), value: model.observabilityMap)
        .task(id: model.isConnected) {
            if model.isConnected { await model.refreshObservability() }
        }
    }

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
                .padding(MayaSpace.s20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else if let map = model.observabilityMap {
            VStack(alignment: .leading, spacing: MayaSpace.s12) {
                choices(map)
                Text(captureLine(map))
                    .font(MayaType.caption)
                    .foregroundStyle(palette.faint)
                ForEach(map.packIssues, id: \.self) { issue in
                    Text("Pack not loaded: \(issue)")
                        .font(MayaType.caption)
                        .foregroundStyle(palette.fault)
                }
            }
            groups(map, palette)
        } else if model.isConnected {
            VStack(spacing: MayaSpace.s8) {
                SkeletonBlock(height: 28)
                ForEach(0..<4, id: \.self) { _ in SkeletonBlock(height: 52) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading the observability map")
        } else {
            Card { EmptyState(reason: "Maya's service is not running, so nothing can be listed.") }
        }
    }

    /// Counts, filter and legend in one.
    private func choices(_ map: ObservabilityMap) -> some View {
        FlowRow {
            ChoiceChip("All", icon: .listBullets, count: map.signals.count, selected: filter == nil) { filter = nil }
                .help("Show every signal, grouped by state.")
            ForEach(ObservabilityState.allCases, id: \.self) { state in
                ChoiceChip(state.title, icon: state.icon, count: map.count(of: state), selected: filter == state) { filter = state }
                    .help(state.explanation)
            }
        }
    }

    private func captureLine(_ map: ObservabilityMap) -> String {
        guard let kind = map.capture.sourceKind else {
            return "No capture is loaded, so no signal can have been seen."
        }
        return "Capture held: \(kind), \(map.capture.frameCount) frames."
    }

    @ViewBuilder
    private func groups(_ map: ObservabilityMap, _ palette: MayaPalette) -> some View {
        let states = filter.map { [$0] } ?? ObservabilityState.allCases
        ForEach(states, id: \.self) { state in
            let signals = map.signals.filter { $0.state == state }
            if !signals.isEmpty {
                SignalGroup(state: state, signals: signals, capture: map.capture)
            } else if filter != nil {
                Text("No signal is in this state.")
                    .font(MayaType.body)
                    .foregroundStyle(palette.muted)
            }
        }
    }
}

/// Signals in one state. What they share, the state and often the reason, is said once.
private struct SignalGroup: View {
    let state: ObservabilityState
    let signals: [ObservabilitySignal]
    let capture: ObservabilityCapture
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let reasons = Set(signals.map(\.reason))
        // A signal no pack defines has no source, rate or sighting, so those columns would be all dashes.
        let hasFacts = signals.contains { $0.source != nil || $0.definedBy != nil }
        QuietSection(state.title, subtitle: reasons.count == 1 ? reasons.first : state.explanation) {
            VStack(spacing: 0) {
                if hasFacts {
                    SignalColumns(signal: Text("Signal"), source: Text("Source"), rate: Text("Rate"), seen: Text("Last seen"), reading: Text("Reading"))
                        .font(MayaType.legend)
                        .foregroundStyle(palette.faint)
                        .padding(.vertical, MayaSpace.s8)
                    Rule()
                }
                RuledRows(signals) { signal in
                    SignalRow(signal: signal, capture: capture, hasFacts: hasFacts, reason: reasons.count > 1 ? signal.reason : nil)
                }
            }
        }
    }
}

/// One set of column widths for the head and every row.
private struct SignalColumns<Signal: View>: View {
    var signal: Signal
    var source: Text?
    var rate: Text?
    var seen: Text?
    var reading: Text

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: MayaSpace.s12) {
            signal.frame(maxWidth: .infinity, alignment: .leading)
            if let source, let rate, let seen {
                source.frame(width: 72, alignment: .leading)
                rate.frame(width: 52, alignment: .leading)
                seen.frame(width: 84, alignment: .leading)
            }
            reading.frame(width: 72, alignment: .trailing)
        }
        .padding(.horizontal, MayaSpace.s8)
    }
}

private struct SignalRow: View {
    let signal: ObservabilitySignal
    let capture: ObservabilityCapture
    let hasFacts: Bool
    let reason: String?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.inspectReading) private var inspectReading

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let reading = signal.reading
        Button {
            inspectReading(signal.name, reading)
        } label: {
            SignalColumns(
                signal: VStack(alignment: .leading, spacing: 2) {
                    Text(signal.name)
                        .font(MayaType.body)
                        .foregroundStyle(palette.text)
                    if let detail {
                        Text(detail)
                            .font(MayaType.caption)
                            .foregroundStyle(palette.faint)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                },
                source: hasFacts ? Text(signal.source?.summary ?? Reading.placeholder).font(MayaType.code) : nil,
                rate: hasFacts ? Text(rate).font(MayaType.caption) : nil,
                seen: hasFacts ? Text(lastSeen).font(MayaType.caption) : nil,
                reading: Text(reading.displayText)
                    .font(MayaType.value(13))
                    .foregroundStyle(reading.isAvailable ? palette.text : palette.faint)
            )
            .foregroundStyle(palette.muted)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .mayaHover()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(signal.name), \(signal.state.label)")
        .accessibilityHint("Opens the inspector")
    }

    /// Who defines the signal, the sensor when the pack names one, and its own reason when
    /// the group does not share one.
    private var detail: String? {
        let definition = signal.definedBy.map { "\($0.packId) \($0.identifier), \($0.verification ?? "verification not stated")" }
        let parts = [definition, signal.sensorType, reason].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: ". ")
    }

    private var rate: String {
        guard let r = signal.updateRateHz else { return Reading.placeholder }
        return "\(r.formatted(.number.precision(.fractionLength(1)))) Hz"
    }

    private var lastSeen: String {
        guard let last = signal.lastSeenNs, let end = capture.lastNs, end >= last else { return "Never" }
        let ago = Double(end - last) / 1e9
        return "\(ago.formatted(.number.precision(.fractionLength(2)))) s before the end"
    }
}
