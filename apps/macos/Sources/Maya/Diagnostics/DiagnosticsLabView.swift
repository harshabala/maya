import MayaKit
import MayaUI
import SwiftUI

/// Diagnostics lab (ADR-015 Stage 1). Maya holds full read-only diagnostic conversations
/// with simulated ECUs, so every control can be watched working before gate B.
/// Everything on this screen comes from the core's own report and evidence log.
struct DiagnosticsLabView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Page(
            item: .diagnostics,
            subtitle: "Maya talks to simulated controllers here, so every safety control can be seen working before anything reaches the car. Each request is predicted first and only runs if its confidence clears the bar."
        ) {
            StatusCapsule("Simulated, can't reach the car", tone: .watch)
                .help("Maya has no route to the adapter for diagnostics.")
        } content: {
            SegmentedPill([false, true], selection: Bindable(model).diagShowsDryRun) {
                $0 ? "Dry run on recording" : "Simulated sessions"
            }
            .fixedSize()
            .accessibilityLabel("Kind of session")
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
                } else {
                    Card {
                        EmptyState(
                            reason: model.isConnected
                                ? "No simulated session yet. Choose a scenario. Maya does not start one until you ask."
                                : "Maya's service is not running, so there is nothing to simulate."
                        )
                    }
                }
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
}

// MARK: - Scenarios

/// Scenario chips. Choosing one runs it in the core straight away.
private struct ScenarioBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(alignment: .leading, spacing: MayaSpace.s8) {
            Text("Each scenario replays one hazard through the real guarded client.")
                .font(MayaType.caption)
                .foregroundStyle(palette.faint)
            FlowRow {
                ForEach(model.diagScenarios) { scenario in
                    let selected = model.diagSelectedScenario == scenario.key && (model.diagReport != nil || model.diagRunning)
                    ChoiceChip(
                        scenario.title, icon: icon(scenario.key),
                        selected: selected, working: selected && model.diagRunning
                    ) {
                        Task { await model.runDiagnostics(scenario.key) }
                    }
                }
            }
        }
    }

    private func icon(_ key: String) -> IconName {
        switch key {
        case "normal": return .sealCheck
        case "extended_session": return .lockSimpleOpen
        case "stale_reply": return .clockCounterClockwise
        case "endless_pending": return .hourglass
        case "noise": return .waveformSlash
        case "negative": return .handPalm
        case "precondition_fails": return .warning
        case "kill_switch": return .power
        default: return .flask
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
                cell("Matched", "\(report.matchedCount) of \(report.steps.count)", palette)
                Rule(.vertical)
                cell("Frames sent", "\(report.framesSent)", palette)
                Rule(.vertical)
                cell("Evidence chain", report.chainValid ? "Every entry verifies" : "Broken", palette, color: report.chainValid ? palette.ok : palette.fault)
            }
            .fixedSize(horizontal: false, vertical: true)
            if let halted = report.halted {
                HStack(spacing: MayaSpace.s8) {
                    Icon(.pauseCircle)
                        .foregroundStyle(palette.watch)
                        .pulseTwice(on: halted)
                    Text("Session halted for owner review: \(halted)")
                        .font(MayaType.caption)
                        .foregroundStyle(palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, MayaSpace.s16)
                .padding(.vertical, MayaSpace.s8)
                .transition(.opacity)
            }
        }
    }

    private func cell(_ label: String, _ value: String, _ palette: MayaPalette, color: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: MayaSpace.s4) {
            Text(label).font(MayaType.legend).foregroundStyle(palette.muted)
            Text(value)
                .font(MayaType.headline)
                .monospacedDigit()
                .foregroundStyle(color ?? palette.text)
                .lineLimit(2)
        }
        .padding(MayaSpace.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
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
                        Icon(.arrowRight, size: MayaIconSize.small)
                        Text(op.requestId)
                        Text(spacedBytes(op.requestHex)).foregroundStyle(palette.text)
                        Icon(.arrowLeft, size: MayaIconSize.small)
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
                        Text(spacedBytes(step.dataHex))
                            .font(MayaType.code)
                            .foregroundStyle(palette.text)
                            .textSelection(.enabled)
                        Text(asciiPreview(hex: step.dataHex))
                            .font(MayaType.code)
                            .foregroundStyle(palette.lotus)
                    }
                    .padding(MayaSpace.s8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.background, in: RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous))
                }
            }
            .padding(MayaSpace.s16)
        }
    }

    private var statusChip: some View {
        switch step.status {
        case "matched": return StatusCapsule("Matched prediction", tone: .ok)
        case "mismatched": return StatusCapsule("Differed, halted", tone: .watch, pulsing: true)
        case "refused": return StatusCapsule("Refused before sending", tone: .info)
        default: return StatusCapsule("Failed, halted", tone: .fault, pulsing: true)
        }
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
                    .foregroundStyle(clears ? palette.muted : palette.watch)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.hairline)
                    Capsule()
                        .fill(clears ? palette.ok : palette.watch)
                        .frame(width: max(4, geo.size.width * confidence))
                    Rectangle()
                        .fill(palette.text)
                        .frame(width: 2, height: 10)
                        .offset(x: geo.size.width * threshold - 1)
                }
            }
            .frame(height: 4)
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
                    subtitle: "Every frame and decision, in order. Each entry's hash covers the one before it."
                ) {
                    Text("\(report.log.count) entries")
                        .font(MayaType.caption)
                        .foregroundStyle(palette.faint)
                }
                RuledRows(report.log) { row($0, palette) }
            }
            .padding(MayaSpace.s16)
        }
    }

    private func row(_ e: DiagReport.LogEntry, _ palette: MayaPalette) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MayaSpace.s12) {
            Icon(e.kind == "tx" ? .arrowUpRight : (e.kind == "rx" ? .arrowDownLeft : .diamond), size: MayaIconSize.small)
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
                        .font(MayaType.title)
                        .foregroundStyle(palette.text)
                    Spacer()
                    StatusCapsule("Nothing sent", tone: .info)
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
                    StatusCapsule(op.ready ? "Would send" : "Held back", tone: op.ready ? .ok : .watch)
                }
                HStack(spacing: MayaSpace.s8) {
                    Text("Would send on \(op.requestId)")
                        .foregroundStyle(palette.muted)
                    ForEach(op.framesHex, id: \.self) { frame in
                        Text(spacedBytes(frame))
                            .foregroundStyle(palette.text)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(palette.background, in: RoundedRectangle(cornerRadius: MayaSpace.s4, style: .continuous))
                    }
                    Text("reply on \(op.responseId)")
                        .foregroundStyle(palette.muted)
                }
                .font(MayaType.code)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(op.checks) { check in
                        HStack(alignment: .firstTextBaseline, spacing: MayaSpace.s8) {
                            Icon(check.passed ? .checkCircle : .xCircle, size: 14)
                                .foregroundStyle(check.passed ? palette.ok : palette.watch)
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
}
