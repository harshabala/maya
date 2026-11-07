import MayaKit
import MayaUI
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        @Bindable var model = model
        ScrollView {
            VStack(alignment: .leading, spacing: MayaSpace.s16) {
                Text("Settings")
                    .font(MayaType.title)
                    .foregroundStyle(palette.text)
                Card {
                    VStack(alignment: .leading, spacing: MayaSpace.s12) {
                        SectionHeader("You", subtitle: "Used in the Home greeting. Stored on this Mac only.", systemImage: "person")
                        TextField("Your name", text: $model.ownerName)
                            .textFieldStyle(.plain)
                            .font(MayaType.body)
                            .foregroundStyle(palette.text)
                            .padding(.horizontal, MayaSpace.s12)
                            .padding(.vertical, 7)
                            .mayaControlChrome()
                            .frame(maxWidth: 320)
                            .accessibilityLabel("Your name")
                    }
                    .padding(MayaSpace.s16)
                }
                Card {
                    VStack(alignment: .leading, spacing: MayaSpace.s12) {
                        SectionHeader("Developer")
                            .padding(.horizontal, MayaSpace.s12)
                            .padding(.top, MayaSpace.s12)
                        Toggle("Developer mode", isOn: $model.developerMode)
                            .font(MayaType.body)
                            .foregroundStyle(palette.text)
                            .padding(.horizontal, MayaSpace.s12)
                            .accessibilityHint("Shows Replay Lab in the sidebar")
                        Text("Developer mode shows Replay Lab. It does not enable a write path.")
                            .font(MayaType.caption)
                            .foregroundStyle(palette.faint)
                            .padding(.horizontal, MayaSpace.s12)
                            .padding(.bottom, MayaSpace.s12)
                    }
                }
                Card {
                    EmptyState(reason: "Vehicle nickname, units, appearance and backup are not editable in this phase. The vehicle name comes from the vehicle profile.")
                }
            }
            .padding(MayaSpace.s16)
        }
    }
}