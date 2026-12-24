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
                } else if findings.isEmpty {
                    Text(model.visibleFindings.isEmpty ? FindingsPresentation.emptyReason : "You have set aside everything I noticed.")
                        .font(MayaType.body)
                        .foregroundStyle(palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    if let label = model.insightReport?.sourceLabel {
                        Text(label)
                            .font(MayaType.caption)
                            .foregroundStyle(palette.faint)
                    }
                    RuledRows(findings) { FindingRow(finding: $0) }
                }
            }
            .animation(MayaMotion.choose(MayaMotion.fade, reduceMotion: reduceMotion), value: findings.map(\.id))
        }
    }
}

/// One finding in a line. How Maya reached it, and what to do about it, are on Insights.
private struct FindingRow: View {
    let finding: InsightFinding
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let verdict: SensorVerdict = finding.level == .confirmed ? .confirmed : .watch
        Button { model.openInsight(finding.anomalies.first?.signal) } label: {
            HStack(spacing: MayaSpace.s12) {
                StatusCapsule(verdict.label, tone: verdict.tone)
                    .help(finding.level.explanation)
                Text(finding.sentence)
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
        .accessibilityHint("Opens Insights")
    }
}
