import MayaKit
import MayaUI
import SwiftUI

struct ModulesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        ScrollView {
            VStack(alignment: .leading, spacing: MayaSpace.s16) {
                VStack(alignment: .leading, spacing: MayaSpace.s4) {
                    Text("ECU gateway modules")
                        .font(MayaType.headline)
                        .foregroundStyle(palette.text)
                    Text("Addresses and roles from the core module map. Part numbers and coding are not read.")
                        .font(MayaType.body)
                        .foregroundStyle(palette.muted)
                }
                Card {
                    VStack(alignment: .leading, spacing: MayaSpace.s8) {
                        SectionHeader("Profile module map")
                            .padding(.horizontal, MayaSpace.s12)
                            .padding(.top, MayaSpace.s12)
                        ModuleMapList(map: model.moduleMap, connected: model.isConnected)
                            .padding(.bottom, MayaSpace.s8)
                    }
                }
            }
            .padding(MayaSpace.s16)
        }
        .background(palette.background)
    }
}

struct ModuleMapList: View {
    let map: ModuleMap?
    let connected: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(alignment: .leading, spacing: MayaSpace.s8) {
            if let map {
                if !map.authoritative {
                    Text("Expected from profile, not yet confirmed")
                        .font(MayaType.caption)
                        .foregroundStyle(palette.muted)
                        .padding(.horizontal, MayaSpace.s12)
                }
                if let note = map.note, !note.isEmpty {
                    Text(note)
                        .font(MayaType.caption)
                        .foregroundStyle(palette.faint)
                        .padding(.horizontal, MayaSpace.s12)
                }
                if map.modules.isEmpty {
                    EmptyState(reason: "The profile lists no modules.")
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(map.modules.enumerated()), id: \.element.id) { index, module in
                            ProfileModuleRow(module: module)
                            if index < map.modules.count - 1 {
                                Rectangle().fill(palette.hairline).frame(height: 1)
                            }
                        }
                    }
                }
            } else {
                EmptyState(reason: connected ? "Module map has not been loaded." : "Not connected")
            }
        }
    }
}

struct ProfileModuleRow: View {
    let module: ProfileModule
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        HStack(spacing: MayaSpace.s8) {
            Text(module.logicalAddress)
                .font(MayaType.code)
                .foregroundStyle(palette.text)
                .frame(width: 28, alignment: .leading)
            Text(module.role)
                .font(MayaType.body)
                .foregroundStyle(palette.text)
            Spacer()
        }
        .padding(.horizontal, MayaSpace.s12)
        .padding(.vertical, MayaSpace.s8)
        .accessibilityLabel("\(module.role), address \(module.logicalAddress), expected from profile")
    }
}
