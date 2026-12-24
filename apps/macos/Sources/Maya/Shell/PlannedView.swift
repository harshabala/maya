import MayaKit
import MayaUI
import SwiftUI

/// What Maya will do once the data for it exists, and what each part is waiting for.
/// One honest page instead of an empty one per feature.
struct PlannedView: View {
    private struct Plan: Identifiable {
        var icon: IconName
        var title: String
        var purpose: String
        var needs: String
        var id: String { title }
    }

    private static let plans: [Plan] = [
        Plan(icon: .record, title: "Recording", purpose: "Capture the car's own traffic, listen-only.", needs: "The CAN adapter"),
        Plan(icon: .roadHorizon, title: "Trips", purpose: "Split what was recorded into drives.", needs: "A recording from the car"),
        Plan(icon: .lightbulb, title: "Insights", purpose: "Show what has changed in the car over time.", needs: "Decoded signals from real trips"),
        Plan(icon: .wrench, title: "Maintenance", purpose: "Keep service records and reminders.", needs: "The car's service history"),
        Plan(icon: .books, title: "Library", purpose: "Hold manuals and procedures for this car.", needs: "The documents themselves"),
    ]

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        Page(item: .planned, subtitle: "What Maya will do next, and what each part is waiting for. None of it writes to the car.") {
            RuledRows(Self.plans) { plan in
                HStack(spacing: MayaSpace.s16) {
                    Icon(plan.icon, size: 20)
                        .foregroundStyle(palette.muted)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(plan.title)
                            .font(MayaType.headline)
                            .foregroundStyle(palette.text)
                        Text(plan.purpose)
                            .font(MayaType.body)
                            .foregroundStyle(palette.muted)
                    }
                    Spacer(minLength: MayaSpace.s16)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Needs")
                            .font(MayaType.legend)
                            .foregroundStyle(palette.faint)
                        Text(plan.needs)
                            .font(MayaType.body)
                            .foregroundStyle(palette.text)
                    }
                    .frame(width: 220, alignment: .leading)
                }
                .padding(.vertical, MayaSpace.s16)
                .accessibilityElement(children: .combine)
            }
        }
    }
}
