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
            .overlay(shape.strokeBorder(focused ? palette.lotus : palette.hairlineStrong, lineWidth: focused ? 2 : 1))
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
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let palette = MayaPalette(colorScheme)
        let shape = RoundedRectangle(cornerRadius: MayaRadius.card, style: .continuous)
        content
            .background(palette.raised, in: shape)
            .overlay(shape.strokeBorder(palette.hairline, lineWidth: 1))
    }
}

/// Hover feedback for anything inspectable: a wash and a pointing-hand cursor (PRD §11).
/// The cursor push and pop stay balanced even if the view disappears mid-hover.
struct HoverWash: ViewModifier {
    var radius: CGFloat
    var pointing = true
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
                if pointing { setCursor(inside) }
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

    func mayaBubble() -> some View {
        modifier(BubbleChrome())
    }

    /// Hover feedback for a table row that is read, not clicked: the wash without the hand.
    func mayaRowHover() -> some View {
        modifier(HoverWash(radius: 0, pointing: false))
    }

    func mayaHover(radius: CGFloat = MayaRadius.control) -> some View {
        modifier(HoverWash(radius: radius))
    }
}

public struct QuietButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        ButtonChrome(configuration: configuration, key: false)
    }
}

/// Key action. Gold text on a gold wash with a gold hairline; it never fills solid gold.
public struct LotusButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        ButtonChrome(configuration: configuration, key: true)
    }
}

/// The shared body of both button styles: one height, one hover, one press.
private struct ButtonChrome: View {
    let configuration: ButtonStyleConfiguration
    var key: Bool
    @State private var hovering = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let shape = RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous)
        let lit = isEnabled && (hovering || configuration.isPressed)
        configuration.label
            .font(MayaType.bodyEmphasis)
            .foregroundStyle(isEnabled ? (key ? palette.lotus : palette.text) : palette.faint)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, MayaSpace.s12)
            .frame(height: 28)
            .background {
                if key, isEnabled {
                    shape.fill(palette.lotusSoft)
                    if lit { shape.fill(palette.lotusSoft) }
                } else {
                    shape.fill(lit ? palette.hover : palette.raised)
                }
            }
            .overlay(shape.strokeBorder(key && isEnabled ? palette.lotus.opacity(0.5) : palette.hairlineStrong, lineWidth: 1))
            .contentShape(shape)
            .pressSpring(configuration.isPressed)
            .onHover { hovering = $0 }
            .animation(MayaMotion.hover, value: hovering)
    }
}

/// Small capsule with a status dot, e.g. "Nothing sent". Colour always has words.
/// With `pulsing`, the dot swells twice when the status changes, then holds still:
/// a change is worth noticing, a steady state is not.
public struct StatusCapsule: View {
    private let text: String
    private let tone: MayaTone
    private let pulsing: Bool
    @Environment(\.colorScheme) private var colorScheme

    public init(_ text: String, tone: MayaTone, pulsing: Bool = false) {
        self.text = text
        self.tone = tone
        self.pulsing = pulsing
    }

    public var body: some View {
        let color = MayaPalette(colorScheme).tone(tone)
        HStack(spacing: 6) {
            StatusDot(tone, pulsingOn: pulsing ? text : nil)
            Text(text)
                .font(MayaType.caption)
                .foregroundStyle(color)
                .lineLimit(1)
        }
        .padding(.horizontal, MayaSpace.s8)
        .frame(height: 20)
        .background(color.opacity(0.12), in: Capsule())
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

/// The 6 pt dot beside a state's words.
public struct StatusDot: View {
    private let tone: MayaTone
    private let trigger: String?
    @Environment(\.colorScheme) private var colorScheme

    public init(_ tone: MayaTone, pulsingOn trigger: String? = nil) {
        self.tone = tone
        self.trigger = trigger
    }

    public var body: some View {
        let dot = Circle()
            .fill(MayaPalette(colorScheme).tone(tone))
            .frame(width: 6, height: 6)
            .accessibilityHidden(true)
        if let trigger { dot.pulseTwice(on: trigger, to: 1.5) } else { dot }
    }
}
