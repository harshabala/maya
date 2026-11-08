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

/// Type scale from PRD §10.2. Sentence case everywhere; mono only for IDs, hex and codes.
public enum MayaType {
    public static let display = Font.system(size: 28, weight: .semibold)
    public static let title = Font.system(size: 20, weight: .semibold)
    public static let headline = Font.system(size: 14, weight: .semibold)
    public static let body = Font.system(size: 13, weight: .regular)
    public static let bodyEmphasis = Font.system(size: 13, weight: .medium)
    public static let caption = Font.system(size: 11, weight: .medium)
    /// Small label above a value. Slightly tracked so it reads as an instrument legend.
    public static let legend = Font.system(size: 11, weight: .medium)
    public static let code = Font.system(size: 11.5, weight: .medium, design: .monospaced)
    /// Readout numerals: SF Pro *Expanded*, like the wide figures of an instrument
    /// cluster. Light at large sizes so they feel engraved, not shouted. Tabular
    /// digits keep values still while they update.
    public static func value(_ size: CGFloat) -> Font {
        .system(size: size, weight: size >= 24 ? .light : .regular).width(.expanded).monospacedDigit()
    }

    /// Maya's own voice: New York, Apple's serif. Used only where the car speaks in the
    /// first person (the greeting, its status line, Ask Maya replies), so the car never
    /// looks like data and data never looks like the car (PRD §9.1).
    public static func voice(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }
    /// The unit beside a readout numeral.
    public static func unit(_ size: CGFloat) -> Font {
        .system(size: max(11, size * 0.42), weight: .medium)
    }
}

/// Springs from PRD §11. Every call site also checks Reduce Motion.
public enum MayaMotion {
    public static let screen = Animation.spring(response: 0.35, dampingFraction: 0.9)
    public static let pill = Animation.spring(response: 0.3, dampingFraction: 0.85)
    public static let hover = Animation.easeOut(duration: 0.12)
    public static let palette = Animation.spring(response: 0.22, dampingFraction: 0.9)
    public static let fade = Animation.easeOut(duration: 0.15)
    /// Lotus breathing while Maya is working: opacity 0.7↔1 over 2.4 s.
    public static let breathe = Animation.easeInOut(duration: 1.2).repeatForever(autoreverses: true)

    /// The spring, or a short cross-fade when the user asked for less motion.
    public static func choose(_ animation: Animation, reduceMotion: Bool) -> Animation {
        reduceMotion ? fade : animation
    }
}

/// Card shadow. Dark is a deep ambient lift; light is short and faint.
public struct MayaShadow: Equatable {
    public var color: Color
    public var radius: CGFloat
    public var y: CGFloat
}

/// Dark and light pairs. Lotus gold is the only accent: selection, focus, Maya's glyph and
/// key actions. Status colours are for `ReadingState` only, always paired with words.
public struct MayaPalette: Equatable {
    public var scheme: ColorScheme

    public init(_ scheme: ColorScheme) {
        self.scheme = scheme
    }

    /// Piano black, the window floor (PRD §10.1).
    public var background: Color { pick(dark: 0x0C0C0D, light: 0xF6F4EF) }
    /// Sidebar and right column: one step off the floor, toward the cabin's walnut.
    public var chrome: Color { pick(dark: 0x100F0D, light: 0xEFECE5) }
    /// Walnut: the L&K cabin's dark brown trim, the one raised object on a page.
    public var surface: Color { pick(dark: 0x15130F, light: 0xFFFDF9) }
    public var raised: Color { pick(dark: 0x1D1A16, light: 0xFFFFFF) }
    public var hover: Color { pick(dark: 0x25221D, light: 0xE9E4DA) }
    public var text: Color { pick(dark: 0xF2EFE8, light: 0x16161A) }
    public var muted: Color { pick(dark: 0x9B968C, light: 0x5E5A54) }
    public var faint: Color { pick(dark: 0x625E57, light: 0x8F897F) }
    public var hairline: Color { ink.opacity(scheme == .dark ? 0.07 : 0.07) }
    public var hairlineStrong: Color { ink.opacity(scheme == .dark ? 0.13 : 0.13) }
    /// The 1 px lit edge along the top of a panel.
    public var lip: Color { scheme == .dark ? Color.white.opacity(0.09) : Color.white.opacity(0.9) }
    /// Hover wash over an inspectable value.
    public var wash: Color { ink.opacity(scheme == .dark ? 0.035 : 0.03) }
    public var lotus: Color { Color(hex: scheme == .dark ? 0xD4AF37 : 0xA88620) }
    /// Selection fill and soft accent backgrounds.
    public var lotusSoft: Color { Color(hex: 0xD4AF37).opacity(scheme == .dark ? 0.11 : 0.14) }
    /// Ambient glow behind Home's hero. Gold at 4 % (PRD §10.1).
    public var glow: Color { Color(hex: 0xD4AF37).opacity(scheme == .dark ? 0.05 : 0.07) }
    public var shadow: MayaShadow {
        scheme == .dark
            ? MayaShadow(color: Color.black.opacity(0.35), radius: 24, y: 8)
            : MayaShadow(color: Color(hex: 0x3A3020).opacity(0.07), radius: 14, y: 5)
    }

    public static let ok = Color(hex: 0x7FB58A)
    public static let watch = Color(hex: 0xD9A441)
    public static let fault = Color(hex: 0xD9655A)
    public static let info = Color(hex: 0x8A8A90)

    public static func status(_ state: ReadingState) -> Color {
        switch state {
        case .ok: return ok
        case .watch, .outOfRange: return watch
        case .fault: return fault
        case .inactive, .unknown: return info
        }
    }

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
