import MayaKit
import MayaUI
import SwiftUI

/// What the vehicle profile says is in this car: the car itself, then its controllers.
struct ModulesView: View {
    private struct Fact: Identifiable {
        var label: String
        var field: ProfileField
        var id: String { label }
    }

    private static let facts = [
        Fact(label: "Model year", field: .modelYear),
        Fact(label: "Engine", field: .engine),
        Fact(label: "Transmission", field: .transmission),
        Fact(label: "Platform", field: .platform),
    ]

    @Environment(AppModel.self) private var model

    var body: some View {
        Page(item: .modules, subtitle: "The car and its controllers, from the vehicle profile. Part numbers and coding are not read.") {
            QuietSection("Vehicle") {
                RuledRows(Self.facts) { fact in
                    KVRow(label: fact.label, reading: model.reading(for: .profile(fact.field)), key: .profile(fact.field), showsReason: false)
                }
            }
            ControllerSection(title: "Controllers")
        }
    }
}

/// The controllers in the module map, in two columns, and whether the bus has confirmed them.
/// Faults and Modules both show it.
struct ControllerSection: View {
    var title: String
    /// Replaces the confirmed or unconfirmed status when the page has something more exact to say.
    var status: String?
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let confirmed = model.moduleMap?.authoritative == true
        QuietSection(title) {
            StatusCapsule(
                status ?? (confirmed ? "Confirmed on the bus" : "Expected, not yet confirmed"),
                tone: status == nil && confirmed ? .ok : .info
            )
        } content: {
            if let modules = model.moduleMap?.modules, !modules.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: MayaSpace.s32)], spacing: 0) {
                    ForEach(modules) { module in
                        VStack(spacing: 0) {
                            HStack(spacing: MayaSpace.s12) {
                                Text(module.logicalAddress)
                                    .font(MayaType.code)
                                    .foregroundStyle(palette.faint)
                                    .frame(width: 24, alignment: .leading)
                                Text(module.role)
                                    .font(MayaType.body)
                                    .foregroundStyle(palette.text)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .frame(height: 36)
                            Rule()
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(module.role), address \(module.logicalAddress), \(status ?? (confirmed ? "confirmed" : "expected from the profile"))")
                    }
                }
            } else {
                Text(model.isConnected ? "The profile lists no controllers." : "Not connected")
                    .font(MayaType.body)
                    .foregroundStyle(palette.muted)
            }
        }
    }
}
