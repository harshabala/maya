import MayaKit
import MayaUI
import SwiftUI

/// Faults: every controller Maya expects, the honest state of its fault memory (not read),
/// and exactly what unlocks reading it. No invented codes.
struct FaultsView: View {
    private struct Step: Identifiable {
        var id: Int
        var title: String
        var detail: String
        var done: Bool
    }

    /// The three steps between today and a real fault list, with where each stands.
    private static let steps = [
        Step(id: 1, title: "Rehearse in simulation", detail: "The fault read runs against simulated controllers in Diagnostics.", done: true),
        Step(id: 2, title: "Dry run on the car", detail: "Maya shows the exact request against the car's real traffic. Nothing is sent.", done: false),
        Step(id: 3, title: "Read one controller at a time", detail: "You arm each read. Maya predicts the answer first, and the kill switch stays live.", done: false),
    ]

    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        Page(
            item: .faults,
            subtitle: "Trouble codes live in each controller's own memory. Reading them means asking the controller, so Maya shows none until that is allowed and has been done."
        ) {
            path(palette)
            ControllerSection(title: "Fault memory by controller", status: "Not read")
        }
    }

    private func path(_ palette: MayaPalette) -> some View {
        Card(role: .hero) {
            VStack(alignment: .leading, spacing: MayaSpace.s20) {
                SectionHeader("How Maya will read faults") {
                    Button {
                        model.selection = .diagnostics
                    } label: {
                        IconLabel("Open Diagnostics", icon: SidebarItem.diagnostics.icon)
                    }
                    .buttonStyle(LotusButtonStyle())
                }
                HStack(alignment: .top, spacing: MayaSpace.s24) {
                    ForEach(Self.steps) { step in
                        HStack(alignment: .top, spacing: MayaSpace.s12) {
                            marker(step, palette)
                            VStack(alignment: .leading, spacing: MayaSpace.s4) {
                                Text(step.title)
                                    .font(MayaType.bodyEmphasis)
                                    .foregroundStyle(palette.text)
                                Text(step.detail)
                                    .font(MayaType.caption)
                                    .lineSpacing(2)
                                    .foregroundStyle(palette.muted)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .accessibilityElement(children: .combine)
                        .accessibilityValue(step.done ? "Done" : "Not yet")
                    }
                }
            }
            .padding(MayaSpace.s20)
        }
    }

    private func marker(_ step: Step, _ palette: MayaPalette) -> some View {
        ZStack {
            Circle()
                .strokeBorder(step.done ? palette.ok : palette.hairlineStrong, lineWidth: 1)
            if step.done {
                Icon(.check, size: MayaIconSize.small)
                    .foregroundStyle(palette.ok)
            } else {
                Text("\(step.id)")
                    .font(MayaType.legend)
                    .foregroundStyle(palette.muted)
            }
        }
        .frame(width: 24, height: 24)
    }
}
