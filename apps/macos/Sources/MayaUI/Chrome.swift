import AppKit
import SwiftUI

struct ControlChrome: ViewModifier {
    var focused: Bool
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let palette = MayaPalette(colorScheme)
        let shape = RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous)
        content
            .background(palette.raised, in: shape)
            .overlay(shape.strokeBorder(focused ? palette.lotus.opacity(0.8) : palette.hairline, lineWidth: 1))
            .shadow(color: focused ? palette.lotus.opacity(0.25) : .clear, radius: 6)
    }
}

/// Selected row: a soft gold wash, no outline. Used by the sidebar pill and palette rows.
struct SelectionChrome: ViewModifier {
    var isSelected: Bool
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let palette = MayaPalette(colorScheme)
        content
            .background(
                isSelected ? palette.lotusSoft : Color.clear,
                in: RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous)
            )
    }
}

struct BubbleChrome: ViewModifier {
    var filled: Bool
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let palette = MayaPalette(colorScheme)
        let shape = RoundedRectangle(cornerRadius: MayaRadius.card, style: .continuous)
        content
            .background(filled ? palette.raised : palette.surface, in: shape)
            .overlay(shape.strokeBorder(palette.hairline, lineWidth: 1))
    }
}

/// Hover feedback for anything inspectable: a 3 % wash and a pointing-hand cursor (PRD §11).
struct HoverWash: ViewModifier {
    var radius: CGFloat
    @State private var hovering = false
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let palette = MayaPalette(colorScheme)
        content
            .background(
                hovering ? palette.wash : Color.clear,
                in: RoundedRectangle(cornerRadius: radius, style: .continuous)
            )
            .animation(MayaMotion.hover, value: hovering)
            .onHover { inside in
                hovering = inside
                if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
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

    func mayaHover(radius: CGFloat = MayaRadius.control) -> some View {
        modifier(HoverWash(radius: radius))
    }
}

public struct QuietButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        let palette = MayaPalette(colorScheme)
        let shape = RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous)
        configuration.label
            .font(MayaType.bodyEmphasis)
            .foregroundStyle(isEnabled ? palette.text : palette.faint)
            .padding(.horizontal, MayaSpace.s12)
            .padding(.vertical, 5)
            .background(configuration.isPressed ? palette.hover : palette.raised.opacity(isEnabled ? 1 : 0.5), in: shape)
            .overlay(shape.strokeBorder(palette.hairline, lineWidth: 1))
    }
}

/// Key action. Gold text on a gold wash with a lit hairline; it never fills solid gold.
public struct LotusButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        let palette = MayaPalette(colorScheme)
        let shape = RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous)
        configuration.label
            .font(MayaType.bodyEmphasis)
            .foregroundStyle(isEnabled ? palette.lotus : palette.faint)
            .padding(.horizontal, MayaSpace.s12)
            .padding(.vertical, 5)
            .background(configuration.isPressed ? palette.lotus.opacity(0.2) : palette.lotusSoft, in: shape)
            .overlay(shape.strokeBorder(palette.lotus.opacity(isEnabled ? 0.45 : 0.15), lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(MayaMotion.hover, value: configuration.isPressed)
    }
}

/// Small capsule with a status dot, e.g. "Replay · mqb-idle.jsonl". Colour always has words.
public struct StatusCapsule: View {
    private let text: String
    private let color: Color
    private let pulsing: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    public init(_ text: String, color: Color, pulsing: Bool = false) {
        self.text = text
        self.color = color
        self.pulsing = pulsing
    }

    public var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
                .shadow(color: color.opacity(0.7), radius: pulse ? 4 : 1)
            Text(text)
                .font(MayaType.caption)
                .foregroundStyle(color)
                .lineLimit(1)
        }
        .padding(.horizontal, MayaSpace.s8)
        .padding(.vertical, 3)
        .background(color.opacity(colorScheme == .dark ? 0.12 : 0.14), in: Capsule())
        .onAppear {
            guard pulsing, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { pulse = true }
        }
        .accessibilityElement(children: .combine)
    }
}
