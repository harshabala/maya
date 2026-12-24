import MayaKit
import SwiftUI

/// A bare icon that acts: a 28 pt target, a hover wash, the shared press, and a tooltip
/// that is also its spoken name.
public struct IconButton: View {
    private let icon: IconName
    private let label: String
    private let isOn: Bool
    private let action: () -> Void
    @State private var hovering = false
    @Environment(\.colorScheme) private var colorScheme

    public init(_ icon: IconName, label: String, isOn: Bool = false, action: @escaping () -> Void) {
        self.icon = icon
        self.label = label
        self.isOn = isOn
        self.action = action
    }

    public var body: some View {
        let palette = MayaPalette(colorScheme)
        let shape = RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous)
        Button(action: action) {
            Icon(icon)
                .foregroundStyle(isOn ? palette.lotus : (hovering ? palette.text : palette.muted))
                .frame(width: 28, height: 28)
                .background(isOn ? palette.lotusSoft : (hovering ? palette.hover : .clear), in: shape)
                .contentShape(shape)
        }
        .buttonStyle(PressableButtonStyle())
        .onHover { hovering = $0 }
        .animation(MayaMotion.hover, value: hovering)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
