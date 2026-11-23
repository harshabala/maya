import MayaKit
import MayaUI
import SwiftUI

/// Diagnostics lab, ADR-015 Stage 1. Maya holds full read-only diagnostic conversations
/// with simulated ECUs, so every control can be watched working before gate B.
/// Everything on this screen comes from the core's own report and evidence log.
struct DiagnosticsLabView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        Group {
            ScrollView {
                VStack(alignment: .leading, spacing: MayaSpace.s20) {
                    header(palette)
                    SegmentedPill([false, true], selection: Bindable(model).diagShowsDryRun) {
                        $0 ? "Dry run on recording" : "Simulated sessions"
                    }
                    .frame(width: 380)
                    if model.diagShowsDryRun {
                        DryRunPanel()
                    } else {
                        ScenarioBar()
                        if let report = model.diagReport {
                            SummaryStrip(report: report)
                            // Steps happen in order (a halt at step 1 is why step 2 is refused),
                            // so they appear in order. A new run rebuilds the list to replay it.
                            VStack(alignment: .leading, spacing: MayaSpace.s12) {
                                ForEach(Array(report.steps.enumerated()), id: \.element.id) { index, step in
                                    StepCard(step: step, operation: report.operation(step.operation), index: index + 1)
                                        .inOrderEntrance(index)
                                }
                            }
                            .id(model.diagRunCount)
                            EvidenceTimeline(report: report)
                        } else if model.isConnected {
                            Card {
                                EmptyState(reason: "No simulated session yet. Choose a scenario. Maya does not start one until you ask.")
                            }
                        } else {
                            Card { EmptyState(reason: "Maya's service is not running, so there is nothing to simulate.") }
                        }
                    }
                }
                .padding(.horizontal, MayaSpace.s24)
                .padding(.vertical, MayaSpace.s20)
                .frame(maxWidth: 980, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
        // A new scenario's report replaces the old one with a cross-fade, not a jump.
        .animation(MayaMotion.fade, value: model.diagReport)
        .animation(MayaMotion.fade, value: model.diagShowsDryRun)
        .task(id: model.isConnected) {
            guard model.isConnected else { return }
            if DiagnosticsPresentation.startsSessionOnAppear, model.diagReport == nil {
                await model.runDiagnostics()
            } else {
                await model.refreshDiagScenarios()
            }
        }
    }

    private func header(_ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: MayaSpace.s8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Diagnostics")
                    .font(MayaType.title)
                    .foregroundStyle(palette.text)
                Spacer(minLength: MayaSpace.s16)
                StatusCapsule("Simulated, can't reach the car", color: MayaPalette.watch)
                    .fixedSize()
                    .help("ADR-015 Stage 1. Maya has no route to the adapter for diagnostics.")
            }
                Text("Maya talks to simulated ECUs here, so every safety control can be seen working before anything reaches the car. Each request is predicted first and only runs if its confidence clears the bar.")
                    .font(MayaType.body)
                    .foregroundStyle(palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Scenarios

/// Scenario chips. Choosing one runs it in the core straight away.
private struct ScenarioBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(alignment: .leading, spacing: MayaSpace.s8) {
            Text("Each scenario replays one hazard from ADR-015 §5 through the real guarded client.")
                .font(MayaType.caption)
                .foregroundStyle(palette.faint)
            FlowChips(items: model.diagScenarios) { scenario in
                let selected = model.diagSelectedScenario == scenario.key && (model.diagReport != nil || model.diagRunning)
                Button {
                    Task { await model.runDiagnostics(scenario.key) }
                } label: {
                    HStack(spacing: 6) {
                        if selected, model.diagRunning {
                            LotusGlyph(size: 11, mood: .working)
                        } else {
                            Image(systemName: icon(scenario.key))
                                .font(.system(size: 11))
                                .foregroundStyle(selected ? palette.lotus : palette.faint)
                        }
                        Text(scenario.title)
                            .font(selected ? MayaType.bodyEmphasis : MayaType.body)
                            .foregroundStyle(selected ? palette.text : palette.muted)
                    }
                    .padding(.horizontal, MayaSpace.s12)
                    .frame(height: 28)
                    .background(selected ? palette.lotusSoft : palette.raised.opacity(0.6), in: Capsule())
                    .overlay(Capsule().strokeBorder(selected ? palette.lotus.opacity(0.35) : palette.hairline, lineWidth: 1))
                    .contentShape(Capsule())
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private func icon(_ key: String) -> String {
        switch key {
        case "normal": return "checkmark.seal"
        case "extended_session": return "lock.open"
        case "stale_reply": return "clock.arrow.circlepath"
        case "endless_pending": return "hourglass"
        case "noise": return "waveform.path.badge.minus"
        case "negative": return "hand.raised"
        case "precondition_fails": return "exclamationmark.triangle"
        case "kill_switch": return "power"
        default: return "circle"
        }
    }
}

/// Wraps chips onto as many lines as the width needs.
private struct FlowChips<Item: Identifiable, Chip: View>: View {
    var items: [Item]
    @ViewBuilder var chip: (Item) -> Chip

    var body: some View {
        FlowLayout(spacing: MayaSpace.s8) {
            ForEach(items) { chip($0) }
        }
    }
}

private struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                y += row + spacing
                x = 0
                row = 0
            }
            x += size.width + spacing
            row = max(row, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, width), height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                y += row + spacing
                x = bounds.minX
                row = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            row = max(row, size.height)
        }
    }
}

// MARK: - Summary

private struct SummaryStrip: View {
    var report: DiagReport
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        Card {
            HStack(spacing: 0) {
                cell("Scenario", report.title, palette)
                divider(palette)
                cell("Matched", "\(report.matchedCount) of \(report.steps.count)", palette)
                divider(palette)
                cell("Frames sent", "\(report.framesSent)", palette)
                divider(palette)
                VStack(alignment: .leading, spacing: MayaSpace.s4) {
                    Text("Evidence chain").font(MayaType.legend).foregroundStyle(palette.muted)
                    StateChip(report.chainValid ? .ok : .fault)
                    Text(report.chainValid ? "Every entry verifies" : "Chain broken")
                        .font(MayaType.caption)
                        .foregroundStyle(palette.faint)
                }
                .padding(MayaSpace.s16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .fixedSize(horizontal: false, vertical: true)
            if let halted = report.halted {
                HStack(alignment: .top, spacing: MayaSpace.s8) {
                    Image(systemName: "pause.circle.fill")
                        .foregroundStyle(MayaPalette.watch)
                        .pulseTwice(on: halted)
                    Text("Session halted for owner review: \(halted)")
                        .font(MayaType.caption)
                        .foregroundStyle(palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, MayaSpace.s16)
                .padding(.bottom, MayaSpace.s12)
                .transition(.opacity)
            }
        }
    }

    private func cell(_ label: String, _ value: String, _ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: MayaSpace.s4) {
            Text(label).font(MayaType.legend).foregroundStyle(palette.muted)
            Text(value)
                .font(.system(size: 17, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(palette.text)
                .lineLimit(2)
        }
        .padding(MayaSpace.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func divider(_ palette: MayaPalette) -> some View {
        Rectangle().fill(palette.hairline).frame(width: 1)
    }
}

// MARK: - Steps

private struct StepCard: View {
    var step: DiagReport.Step
    var operation: DiagReport.Operation?
    var index: Int
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        Card {
            VStack(alignment: .leading, spacing: MayaSpace.s12) {
                HStack(alignment: .firstTextBaseline, spacing: MayaSpace.s12) {
                    Text("\(index)")
                        .font(MayaType.code)
                        .foregroundStyle(palette.faint)
                        .frame(width: 16)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(operation?.description ?? step.operation)
                            .font(MayaType.headline)
                            .foregroundStyle(palette.text)
                        Text(step.operation)
                            .font(MayaType.code)
                            .foregroundStyle(palette.faint)
                    }
                    Spacer()
                    statusChip
                }
                if let op = operation {
                    HStack(spacing: MayaSpace.s8) {
                        Text("ECU \(op.ecu)")
                        Image(systemName: "arrow.right").font(.system(size: 9, weight: .semibold))
                        Text(op.requestId)
                        Text(spaced(op.requestHex)).foregroundStyle(palette.text)
                        Image(systemName: "arrow.left").font(.system(size: 9, weight: .semibold))
                        Text(op.responseId)
                    }
                    .font(MayaType.code)
                    .foregroundStyle(palette.muted)
                    ConfidenceBar(confidence: step.confidence, threshold: op.stage3Threshold)
                    Text("\(op.tier) evidence: \(op.evidence)")
                        .font(MayaType.caption)
                        .foregroundStyle(palette.faint)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(step.detail)
                    .font(MayaType.body)
                    .foregroundStyle(palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if !step.dataHex.isEmpty {
                    HStack(alignment: .firstTextBaseline, spacing: MayaSpace.s12) {
                        Text(spaced(step.dataHex))
                            .font(MayaType.code)
                            .foregroundStyle(palette.text)
                            .textSelection(.enabled)
                        Text(asciiPreview(hex: step.dataHex))
                            .font(MayaType.code)
                            .foregroundStyle(palette.lotus)
                    }
                    .padding(MayaSpace.s8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.background.opacity(0.6), in: RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous))
                }
            }
            .padding(MayaSpace.s16)
        }
    }

    private var statusChip: some View {
        switch step.status {
        case "matched": return StatusCapsule("Matched prediction", color: MayaPalette.ok)
        case "mismatched": return StatusCapsule("Differed, halted", color: MayaPalette.watch, pulsing: true)
        case "refused": return StatusCapsule("Refused before sending", color: MayaPalette.info)
        default: return StatusCapsule("Failed, halted", color: MayaPalette.fault, pulsing: true)
        }
    }

    private func spaced(_ hex: String) -> String {
        stride(from: 0, to: hex.count, by: 2).map { i -> String in
            let start = hex.index(hex.startIndex, offsetBy: i)
            return String(hex[start..<hex.index(start, offsetBy: min(2, hex.count - i))])
        }
        .joined(separator: " ")
    }
}

/// Prediction confidence against the bar a real car would need at Stage 3.
private struct ConfidenceBar: View {
    var confidence: Double
    var threshold: Double
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let clears = confidence >= threshold
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Predicted confidence")
                    .font(MayaType.caption)
                    .foregroundStyle(palette.faint)
                Spacer()
                Text("\(Int((confidence * 100).rounded()))%, needs \(Int((threshold * 100).rounded()))% on a real car")
                    .font(MayaType.caption)
                    .monospacedDigit()
                    .foregroundStyle(clears ? palette.muted : MayaPalette.watch)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.hairline)
                    Capsule()
                        .fill(clears ? MayaPalette.ok : MayaPalette.watch)
                        .frame(width: max(4, geo.size.width * confidence))
                    Rectangle()
                        .fill(palette.text)
                        .frame(width: 1.5, height: 12)
                        .offset(x: geo.size.width * threshold - 0.75)
                }
            }
            .frame(height: 6)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Confidence \(Int(confidence * 100)) percent, threshold \(Int(threshold * 100)) percent")
        }
    }
}

// MARK: - Evidence

private struct EvidenceTimeline: View {
    var report: DiagReport
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        Card {
            VStack(alignment: .leading, spacing: MayaSpace.s12) {
                SectionHeader(
                    "Evidence log",
                    subtitle: "Every frame and decision, in order. Each entry's hash covers the one before it.",
                    systemImage: "link"
                ) {
                    Text("\(report.log.count) entries")
                        .font(MayaType.caption)
                        .foregroundStyle(palette.faint)
                }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(report.log) { entry in
                        row(entry, palette)
                        Rectangle().fill(palette.hairline).frame(height: 1)
                    }
                }
            }
            .padding(MayaSpace.s16)
        }
    }

    private func row(_ e: DiagReport.LogEntry, _ palette: MayaPalette) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MayaSpace.s12) {
            Image(systemName: e.kind == "tx" ? "arrow.up.right" : (e.kind == "rx" ? "arrow.down.left" : "diamond"))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(e.kind == "decision" ? palette.lotus : palette.muted)
                .frame(width: 14)
            Text("\(e.atMs) ms")
                .frame(width: 64, alignment: .trailing)
                .foregroundStyle(palette.faint)
            Text(e.canId ?? "")
                .frame(width: 48, alignment: .leading)
                .foregroundStyle(palette.muted)
            VStack(alignment: .leading, spacing: 2) {
                Text(e.note)
                    .font(MayaType.caption)
                    .foregroundStyle(e.kind == "decision" ? palette.text : palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if !e.bytesHex.isEmpty, e.kind != "decision" {
                    Text(e.bytesHex)
                        .foregroundStyle(palette.faint)
                }
            }
            Spacer(minLength: MayaSpace.s8)
            Text(e.hash)
                .foregroundStyle(palette.faint)
                .help("First 6 bytes of this entry's SHA-256")
        }
        .font(MayaType.code)
        .padding(.vertical, 6)
    }
}

// MARK: - Dry run (ADR-015 Stage 2 analysis)

/// The frames Maya would send, checked against the traffic it holds. Nothing is sent.
private struct DryRunPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(alignment: .leading, spacing: MayaSpace.s16) {
            if let report = model.dryRun, report.observedFrames > 0 {
                verdict(report, palette)
                ForEach(report.operations) { op in
                    DryRunCard(op: op)
                }
            } else {
                Card {
                    EmptyState(
                        reason: "The dry run analyses traffic Maya has listened to. Load a recording, or capture from the car in listen-only mode, and Maya will show exactly what it would send. Nothing is ever sent from here.",
                        actionTitle: "Load replay…"
                    ) {
                        model.paletteQuery = "fixture"
                        model.palettePresented = true
                    }
                }
            }
        }
        .animation(MayaMotion.fade, value: model.dryRun)
        .task(id: model.frames.count) { await model.runDryRun() }
    }

    private func verdict(_ r: DryRunReport, _ palette: MayaPalette) -> some View {
        Card(role: .hero) {
            VStack(alignment: .leading, spacing: MayaSpace.s12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(r.readyCount) of \(r.operations.count) reads ready")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(palette.text)
                    Spacer()
                    StatusCapsule("Nothing sent", color: MayaPalette.info)
                }
                Text(summary(r))
                    .font(MayaType.body)
                    .foregroundStyle(palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: MayaSpace.s24) {
                    fact("Source", r.source.map { $0 == "serial" ? "Live capture" : "Recording" } ?? "None", palette)
                    fact("Bitrate", "\(r.bitrateBps / 1000) kbit/s, \(r.bitrateConfirmed ? "confirmed" : "assumed")", palette)
                    fact("Observed", "\(r.observedFrames) frames from \(r.observedIds) IDs", palette)
                    fact("Bus load", r.busLoad.map { String(format: "%.1f%%", $0 * 100) } ?? Reading.placeholder, palette)
                    fact("Other testers", r.diagnosticIdsSeen.isEmpty ? "None seen" : r.diagnosticIdsSeen.joined(separator: ", "), palette)
                }
            }
            .padding(MayaSpace.s20)
        }
    }

    private func summary(_ r: DryRunReport) -> String {
        if !r.diagnosticIdsSeen.isEmpty {
            return "Another diagnostic tool is active on this bus. Maya will not send anything while it is."
        }
        if !r.bitrateConfirmed {
            return "This is a recording, so its bitrate is only assumed. On the car, a live listen-only capture confirms the rate, and then the remaining checks decide."
        }
        return r.readyCount == r.operations.count
            ? "Every catalogue read passes its checks on this bus."
            : "Some reads are held back. Each card says why."
    }

    private func fact(_ label: String, _ value: String, _ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(MayaType.legend).foregroundStyle(palette.faint)
            Text(value).font(MayaType.bodyEmphasis).monospacedDigit().foregroundStyle(palette.text).lineLimit(2)
        }
    }
}

private struct DryRunCard: View {
    var op: DryRunReport.Operation
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        Card {
            VStack(alignment: .leading, spacing: MayaSpace.s12) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(op.description).font(MayaType.headline).foregroundStyle(palette.text)
                        Text(op.id).font(MayaType.code).foregroundStyle(palette.faint)
                    }
                    Spacer()
                    StatusCapsule(op.ready ? "Would send" : "Held back", color: op.ready ? MayaPalette.ok : MayaPalette.watch)
                }
                HStack(spacing: MayaSpace.s8) {
                    Text("Would send on \(op.requestId)")
                        .foregroundStyle(palette.muted)
                    ForEach(op.framesHex, id: \.self) { frame in
                        Text(spaced(frame))
                            .foregroundStyle(palette.text)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(palette.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                    Text("reply on \(op.responseId)")
                        .foregroundStyle(palette.muted)
                }
                .font(MayaType.code)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(op.checks) { check in
                        HStack(alignment: .firstTextBaseline, spacing: MayaSpace.s8) {
                            Image(systemName: check.passed ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(check.passed ? MayaPalette.ok : MayaPalette.watch)
                            Text(check.name)
                                .font(MayaType.bodyEmphasis)
                                .foregroundStyle(palette.text)
                                .frame(width: 190, alignment: .leading)
                            Text(check.detail)
                                .font(MayaType.caption)
                                .foregroundStyle(check.passed ? palette.faint : palette.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .padding(MayaSpace.s16)
        }
    }

    private func spaced(_ hex: String) -> String {
        stride(from: 0, to: hex.count, by: 2).map { i -> String in
            let start = hex.index(hex.startIndex, offsetBy: i)
            return String(hex[start..<hex.index(start, offsetBy: min(2, hex.count - i))])
        }
        .joined(separator: " ")
    }
}
