import MayaKit
import SwiftUI

public enum MayaRadius {
    public static let control: CGFloat = 8
    public static let card: CGFloat = 14
    public static let hero: CGFloat = 20
}

public enum MayaSpace {
    public static let s2: CGFloat = 2
    public static let s4: CGFloat = 4
    public static let s8: CGFloat = 8
    public static let s12: CGFloat = 12
    public static let s16: CGFloat = 16
    public static let s20: CGFloat = 20
    public static let s24: CGFloat = 24
    public static let s32: CGFloat = 32
    public static let s48: CGFloat = 48
}

/// Sizes for `Icon`. Small icons use Phosphor's bold drawing so their strokes match the
/// text beside them; the rest use regular.
public enum MayaIconSize {
    public static let small: CGFloat = 12
    public static let regular: CGFloat = 16
    public static let large: CGFloat = 24
}

/// Type scale from PRD §10.2. Sentence case everywhere; mono only for IDs, hex and codes.
/// Two weights, regular and medium: size and colour carry the rest of the hierarchy.
public enum MayaType {
    public static let title = Font.system(size: 22, weight: .medium)
    public static let headline = Font.system(size: 14, weight: .medium)
    /// The search field of the command palette.
    public static let field = Font.system(size: 15, weight: .regular)
    public static let body = Font.system(size: 13, weight: .regular)
    public static let bodyEmphasis = Font.system(size: 13, weight: .medium)
    public static let caption = Font.system(size: 12, weight: .regular)
    /// Small label above a value, and table column heads.
    public static let legend = Font.system(size: 11, weight: .medium)
    public static let code = Font.system(size: 12, weight: .regular, design: .monospaced)
    /// Readout numerals: SF Pro *Expanded*, like the wide figures of an instrument
    /// cluster. Tabular digits keep values still while they update.
    public static func value(_ size: CGFloat) -> Font {
        .system(size: size, weight: .regular).width(.expanded).monospacedDigit()
    }

    /// Maya's own voice: New York, Apple's serif. Used only where the car speaks in the
    /// first person (the greeting, its status line, Ask Maya replies), so the car never
    /// looks like data and data never looks like the car (PRD §9.1).
    public static func voice(_ size: CGFloat) -> Font {
        .system(size: size, weight: .regular, design: .serif)
    }
    /// The unit beside a readout numeral.
    public static func unit(_ size: CGFloat) -> Font {
        .system(size: max(11, size * 0.42), weight: .regular)
    }
}

/// Motion from PRD §11, tuned by the motion audit: fast, custom-eased, and never
/// moving on its own. Every call site goes through `choose` for Reduce Motion.
public enum MayaMotion {
    /// A strong ease-out: quick start, soft landing. Built-in `easeOut` is too weak.
    public static func curve(_ duration: Double) -> Animation {
        .timingCurve(0.23, 1, 0.32, 1, duration: duration)
    }
    /// Moving between screens: a short cross-fade. Navigation happens dozens of times
    /// a session (and from ⌘1–9), so it must never feel like waiting.
    public static let nav = curve(0.18)
    /// Panels opening or reflowing (Inspector, evidence, chat messages). A little overshoot,
    /// so a panel arrives with weight instead of stopping dead.
    public static let screen = Animation.spring(response: 0.36, dampingFraction: 0.8)
    /// The marker that slides between options (sidebar, segmented control).
    public static let pill = Animation.spring(response: 0.32, dampingFraction: 0.74)
    /// A press sinks quickly and springs back when released.
    public static let press = Animation.spring(response: 0.26, dampingFraction: 0.55)
    public static let hover = curve(0.15)
    /// The palette opens from the keyboard many times a session, so it stays short.
    public static let palette = Animation.spring(response: 0.24, dampingFraction: 0.82)
    public static let fade = curve(0.15)
    /// Lotus breathing while Maya is working: opacity 0.7↔1 over 2.4 s.
    public static let breathe = Animation.easeInOut(duration: 1.2).repeatForever(autoreverses: true)

    /// The animation, or a short cross-fade when the user asked for less motion.
    public static func choose(_ animation: Animation, reduceMotion: Bool) -> Animation {
        reduceMotion ? fade : animation
    }

    /// Enter with a small rise; exit with a plain fade (exits are subtler than entrances).
    /// Reduce Motion: fade both ways.
    public static func rise(_ reduceMotion: Bool, by distance: CGFloat = 6) -> AnyTransition {
        reduceMotion
            ? .opacity
            : .asymmetric(insertion: .opacity.combined(with: .offset(y: distance)), removal: .opacity)
    }
}

/// Moments that should play once per launch, not on every visit (the lotus drawing
/// itself, the bus trace sweeping in for a new source).
@MainActor
public enum MomentLedger {
    private static var played: Set<String> = []

    /// True the first time `key` is asked for; false afterwards.
    public static func claim(_ key: String) -> Bool {
        played.insert(key).inserted
    }

    /// Whether `key` already played, without claiming it.
    public static func hasPlayed(_ key: String) -> Bool {
        played.contains(key)
    }
}

/// Shadow under a raised object. Dark is a deep ambient lift; light is short and faint.
public struct MayaShadow: Equatable {
    public var color: Color
    public var radius: CGFloat
    public var y: CGFloat
}

/// A machine state, shown as a colour that always has words or an icon beside it.
public enum MayaTone: Sendable {
    case ok, watch, fault, info

    public init(_ state: ReadingState) {
        switch state {
        case .ok: self = .ok
        case .watch, .outOfRange: self = .watch
        case .fault: self = .fault
        case .inactive, .unknown: self = .info
        }
    }
}

/// Dark and light pairs. Lotus gold is the only accent: selection, focus, Maya's glyph and
/// key actions. Tones are for machine state only, always paired with words.
/// Every text colour clears 4.5:1 on every surface; `scripts/check_design.py` proves it.
public struct MayaPalette: Equatable {
    public var scheme: ColorScheme

    public init(_ scheme: ColorScheme) {
        self.scheme = scheme
    }

    /// Piano black, the window floor (PRD §10.1).
    public var background: Color { pick(dark: 0x0C0C0D, light: 0xF6F4EF) }
    /// Sidebar, toolbar and Inspector: one step off the floor, toward the cabin's walnut.
    public var chrome: Color { pick(dark: 0x100F0D, light: 0xEFECE5) }
    /// Walnut: the L&K cabin's dark brown trim, for raised objects.
    public var surface: Color { pick(dark: 0x15130F, light: 0xFFFDF9) }
    public var raised: Color { pick(dark: 0x1D1A16, light: 0xFFFFFF) }
    public var hover: Color { pick(dark: 0x25221D, light: 0xE9E4DA) }
    public var text: Color { pick(dark: 0xF2EFE8, light: 0x16161A) }
    public var muted: Color { pick(dark: 0xACA69B, light: 0x57534C) }
    public var faint: Color { pick(dark: 0x99938A, light: 0x68635A) }
    public var lotus: Color { pick(dark: 0xD4AF37, light: 0x775C0E) }
    /// Text and icons on solid lotus gold.
    public var onLotus: Color { pick(dark: 0x16130A, light: 0xFFFDF9) }

    public var hairline: Color { ink.opacity(0.08) }
    public var hairlineStrong: Color { ink.opacity(0.16) }
    /// The 1 px lit edge along the top of the hero object.
    public var lip: Color { Color.white.opacity(scheme == .dark ? 0.12 : 0.9) }
    /// Hover wash over an inspectable value.
    public var wash: Color { ink.opacity(scheme == .dark ? 0.045 : 0.04) }
    /// Dims the window behind the command palette.
    public var scrim: Color { Color.black.opacity(scheme == .dark ? 0.5 : 0.2) }
    /// Selection fill and soft accent backgrounds.
    public var lotusSoft: Color { Color(hex: 0xD4AF37).opacity(scheme == .dark ? 0.11 : 0.16) }
    public var shadow: MayaShadow {
        scheme == .dark
            ? MayaShadow(color: Color.black.opacity(0.35), radius: 24, y: 8)
            : MayaShadow(color: Color(hex: 0x3A3020).opacity(0.07), radius: 14, y: 5)
    }
    /// Under the command palette and the floating Ask bar.
    public var floatingShadow: MayaShadow {
        MayaShadow(color: Color.black.opacity(scheme == .dark ? 0.5 : 0.16), radius: 36, y: 16)
    }

    public func tone(_ tone: MayaTone) -> Color {
        switch tone {
        case .ok: return pick(dark: 0x7FB58A, light: 0x2F6B41)
        case .watch: return pick(dark: 0xD9A441, light: 0x7A5206)
        case .fault: return pick(dark: 0xE27A6F, light: 0xA5382D)
        case .info: return pick(dark: 0x9A9A9F, light: 0x5C5C63)
        }
    }
    public var ok: Color { tone(.ok) }
    public var watch: Color { tone(.watch) }
    public var fault: Color { tone(.fault) }
    public var info: Color { tone(.info) }

    private var ink: Color { scheme == .dark ? .white : .black }

    private func pick(dark: UInt32, light: UInt32) -> Color {
        Color(hex: scheme == .dark ? dark : light)
    }
}

public extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }
}
