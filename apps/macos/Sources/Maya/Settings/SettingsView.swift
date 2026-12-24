import MayaKit
import MayaUI
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var nameFocused: Bool

    var body: some View {
        let palette = MayaPalette(colorScheme)
        @Bindable var model = model
        Page(item: .settings, subtitle: "The car's name and details come from its vehicle profile.") {
            VStack(spacing: 0) {
                row("Your name", "Used in the greeting on Home.", palette) {
                    TextField("Name", text: $model.ownerName)
                        .textFieldStyle(.plain)
                        .font(MayaType.body)
                        .foregroundStyle(palette.text)
                        .focused($nameFocused)
                        .padding(.horizontal, MayaSpace.s12)
                        .frame(width: 220, height: 28)
                        .mayaControlChrome(focused: nameFocused)
                        .accessibilityLabel("Your name")
                }
                Rule()
                row("Developer mode", "Adds Replay lab to the sidebar. It does not enable a write path.", palette) {
                    Toggle("Developer mode", isOn: $model.developerMode)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .tint(palette.lotus)
                        .accessibilityHint("Shows Replay lab in the sidebar")
                }
            }
            .frame(maxWidth: 640)
            BackupSettings()
                .frame(maxWidth: 640)
        }
    }

    private func row(_ title: String, _ detail: String, _ palette: MayaPalette, @ViewBuilder control: () -> some View) -> some View {
        HStack(spacing: MayaSpace.s24) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(MayaType.bodyEmphasis)
                    .foregroundStyle(palette.text)
                Text(detail)
                    .font(MayaType.caption)
                    .foregroundStyle(palette.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            control()
        }
        .padding(.vertical, MayaSpace.s16)
    }
}
