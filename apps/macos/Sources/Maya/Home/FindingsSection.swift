import MayaKit
import MayaUI
import SwiftUI

/// What Maya has noticed. With no decoded signals from the car there is nothing to notice,
/// so by default this says so. The owner can switch on demo findings from synthetic trips;
/// the list says they are demo data and none is presented as the car's.
struct FindingsSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let findings = model.openFindings
        let weakSpots = model.weakSpotsShowing
        QuietSection(
            "Findings",
            subtitle: "Changes Maya has noticed against this car's own usual ranges.",
            accessory: {
                if model.isConnected {
                    Button(model.demoFindingsEnabled ? "Hide demo data" : "Show demo data") {
                        Task { await model.setDemoFindings(!model.demoFindingsEnabled) }
                    }
                    .buttonStyle(QuietButtonStyle())
                    .help("Findings from synthetic trips Maya generates, to show what a finding looks like. They are not from the car.")
                }
            }
        ) {
            VStack(alignment: .leading, spacing: MayaSpace.s12) {
                if let error = model.insightError {
                    Text("Demo findings could not be loaded: \(error)")
                        .font(MayaType.body)
                        .foregroundStyle(palette.fault)
                } else if findings.isEmpty, weakSpots.isEmpty {
                    Text(model.visibleFindings.isEmpty ? FindingsPresentation.emptyReason : "You have set aside everything I noticed.")
                        .font(MayaType.body)
                        .foregroundStyle(palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    if model.demoFindingsEnabled, let label = model.insightReport?.sourceLabel {
                        Text(label)
                            .font(MayaType.caption)
                            .foregroundStyle(palette.faint)
                    }
                    if !weakSpots.isEmpty {
                        RuledRows(weakSpots) { WeakSpotRow(story: $0) }
                        if !findings.isEmpty { Rule() }
                    }
                    RuledRows(findings) { FindingRow(finding: $0) }
                }
            }
            .animation(MayaMotion.choose(MayaMotion.fade, reduceMotion: reduceMotion), value: findings.map(\.id))
        }
    }
}

/// A known weak spot showing its first sign. Its history is on Health.
private struct WeakSpotRow: View {
    let story: WeakSpotStory
    @Environment(AppModel.self) private var model

    var body: some View {
        SignRow(
            label: story.label, tone: (story.report.state(story.spot) ?? .watch).tone,
            text: story.headline
        ) { model.openWeakSpot(story.spot) }
            .accessibilityHint("Opens Health")
    }
}

/// One finding in a line. How Maya reached it, and what to do about it, are on Insights.
private struct FindingRow: View {
    let finding: InsightFinding
    @Environment(AppModel.self) private var model

    var body: some View {
        let verdict: SensorVerdict = finding.level == .confirmed ? .confirmed : .watch
        SignRow(label: verdict.label, tone: verdict.tone, text: finding.sentence) {
            model.openInsight(finding.anomalies.first?.signal)
        }
        .help(finding.level.explanation)
        .accessibilityHint("Opens Insights")
    }
}

private struct SignRow: View {
    let label: String
    let tone: MayaTone
    let text: String
    let open: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        Button(action: open) {
            HStack(spacing: MayaSpace.s12) {
                StatusCapsule(label, tone: tone)
                Text(text)
                    .font(MayaType.body)
                    .foregroundStyle(palette.text)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Icon(.caretRight, size: MayaIconSize.small)
                    .foregroundStyle(palette.faint)
            }
            .padding(.vertical, MayaSpace.s12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .mayaRowHover()
    }
}
