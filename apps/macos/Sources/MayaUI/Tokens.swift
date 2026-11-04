import MayaKit
import SwiftUI

public enum MayaRadius {
    public static let control: CGFloat = 8
    public static let card: CGFloat = 14
    public static let hero: CGFloat = 20
}

public enum MayaSpace {
    public static let s4: CGFloat = 4
    public static let s8: CGFloat = 8
    public static let s12: CGFloat = 12
    public static let s16: CGFloat = 16
    public static let s24: CGFloat = 24
    public static let s32: CGFloat = 32
}

/// Sizes from PRD §10.2. Line height is the second number; SwiftUI applies it as extra leading.
public enum MayaType {
    public static let display = Font.system(size: 34, weight: .semibold)
    public static let title = Font.system(size: 20, weight: .semibold)
    public static let headline = Font.system(size: 15, weight: .semibold)
    public static let body = Font.system(size: 13, weight: .regular)
    public static let caption = Font.system(size: 11, weight: .medium)
    public static let code = Font.system(size: 12, weight: .medium, design: .monospaced)
    /// Hero and tile numerals. Rounded, with tabular digits. Not a terminal face.
    public static func value(_ size: CGFloat) -> Font {
        .system(size: size, weight: .semibold, design: .rounded).monospacedDigit()
    }
}

/// Card shadow. Dark stays heavy; light is a short, faint lift.
public struct MayaShadow: Equatable {
    public var color: Color
    public var radius: CGFloat
    public var y: CGFloat
}

/// Dark and light pairs. Lotus gold is the only accent. Status colours are for `ReadingState` only.
public struct MayaPalette: Equatable {
    public var scheme: ColorScheme

    public init(_ scheme: ColorScheme) {
        self.scheme = scheme
    }

    public var background: Color { pick(dark: 0x0C0C0D, light: 0xF6F4EF) }
    public var surface: Color { pick(dark: 0x161618, light: 0xFFFCF7) }
    public var raised: Color { pick(dark: 0x1E1E22, light: 0xFFFFFF) }
    public var hover: Color { pick(dark: 0x2A2A2E, light: 0xEBE6DC) }
    public var text: Color { pick(dark: 0xF4F1EA, light: 0x16161A) }
    public var muted: Color { pick(dark: 0xA39E94, light: 0x5E5A54) }
    public var faint: Color { pick(dark: 0x6E6A62, light: 0x8A847A) }
    public var hairline: Color { scheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.06) }
    public var hairlineStrong: Color { scheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.12) }
    /// 1 px lip on a card. White in the dark theme, ink in the light theme, both at 6%.
    public var lip: Color { scheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.06) }
    public var lotus: Color { Color(hex: 0xD4AF37) }
    public var shadow: MayaShadow {
        scheme == .dark
            ? MayaShadow(color: Color.black.opacity(0.35), radius: 24, y: 8)
            : MayaShadow(color: Color.black.opacity(0.08), radius: 16, y: 6)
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
