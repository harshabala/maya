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
/// The cursor push and pop stay balanced even if the view disappears mid-hover.
struct HoverWash: ViewModifier {
    var radius: CGFloat
    @State private var hovering = false
    @State private var cursorPushed = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let palette = MayaPalette(colorScheme)
        content
            .background(
                hovering ? palette.wash : Color.clear,
                in: RoundedRectangle(cornerRadius: radius, style: .continuous)
            )
            .animation(MayaMotion.choose(MayaMotion.hover, reduceMotion: reduceMotion), value: hovering)
            .onHover { inside in
                hovering = inside
                setCursor(inside)
            }
            .onDisappear { setCursor(false) }
    }

    private func setCursor(_ pointing: Bool) {
        if pointing, !cursorPushed {
            NSCursor.pointingHand.push()
            cursorPushed = true
        } else if !pointing, cursorPushed {
            NSCursor.pop()
            cursorPushed = false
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? 0.97 : 1))
            .animation(MayaMotion.choose(MayaMotion.hover, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

/// Key action. Gold text on a gold wash with a lit hairline; it never fills solid gold.
public struct LotusButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? 0.97 : 1))
            .animation(MayaMotion.choose(MayaMotion.hover, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

/// Small capsule with a status dot, e.g. "Replay of mqb-idle.jsonl". Colour always has words.
/// With `pulsing`, the dot glows twice when the status changes, then holds still:
/// a change is worth noticing, a steady state is not.
public struct StatusCapsule: View {
    private let text: String
    private let color: Color
    private let pulsing: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glow = false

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
                .shadow(color: color.opacity(0.8), radius: glow ? 5 : 1)
            Text(text)
                .font(MayaType.caption)
                .foregroundStyle(color)
                .lineLimit(1)
        }
        .padding(.horizontal, MayaSpace.s8)
        .padding(.vertical, 3)
        .background(color.opacity(colorScheme == .dark ? 0.12 : 0.14), in: Capsule())
        .task(id: text) { await pulseTwice() }
        .accessibilityElement(children: .combine)
    }

    private func pulseTwice() async {
        guard pulsing, !reduceMotion else { return }
        for _ in 0..<2 {
            withAnimation(MayaMotion.curve(0.35)) { glow = true }
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(MayaMotion.curve(0.45)) { glow = false }
            try? await Task.sleep(for: .milliseconds(450))
        }
    }
}
