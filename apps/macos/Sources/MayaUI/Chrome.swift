import SwiftUI

struct ControlChrome: ViewModifier {
    var focused: Bool
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let palette = MayaPalette(colorScheme)
        content
            .background(palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous)
                    .stroke(focused ? palette.lotus : palette.hairline, lineWidth: focused ? 1.5 : 1)
            )
    }
}

struct SelectionChrome: ViewModifier {
    var isSelected: Bool
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let palette = MayaPalette(colorScheme)
        content
            .background(isSelected ? palette.raised : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous)
                    .stroke(isSelected ? palette.lotus : Color.clear, lineWidth: 1)
            )
    }
}

struct BubbleChrome: ViewModifier {
    var filled: Bool
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let palette = MayaPalette(colorScheme)
        content
            .background(filled ? palette.raised : palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous)
                    .stroke(palette.hairlineStrong, lineWidth: 1)
            )
    }
}

public extension View {
    func mayaControlChrome(focused: Bool = false) -> some View {
        modifier(ControlChrome(focused: focused))
    }

    func mayaSelectionChrome(isSelected: Bool) -> some View {
        modifier(SelectionChrome(isSelected: isSelected))
    }

    func mayaBubble(filled: Bool = true) -> some View {
        modifier(BubbleChrome(filled: filled))
    }
}

public struct QuietButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        let palette = MayaPalette(colorScheme)
        configuration.label
            .font(MayaType.caption)
            .foregroundStyle(configuration.isPressed ? palette.faint : palette.text)
            .padding(.horizontal, MayaSpace.s12)
            .padding(.vertical, MayaSpace.s4)
            .background(configuration.isPressed ? palette.hover : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous)
                    .stroke(palette.hairline, lineWidth: 1)
            )
    }
}

public struct LotusButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        let palette = MayaPalette(colorScheme)
        configuration.label
            .font(MayaType.caption)
            .foregroundStyle(palette.lotus)
            .padding(.horizontal, MayaSpace.s12)
            .padding(.vertical, MayaSpace.s4)
            .background(configuration.isPressed ? palette.hover : palette.raised)
            .clipShape(RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous)
                    .stroke(palette.lotus.opacity(0.7), lineWidth: 1)
            )
    }
}
