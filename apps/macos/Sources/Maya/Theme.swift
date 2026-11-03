import MayaKit
import SwiftUI

// MARK: - Maya Intelligence Layer Design Tokens

public enum MayaTheme {
    // Surfaces: Premium automotive dark cockpit
    public static let bg = Color(hex: 0x0D0F12)
    public static let surface = Color(hex: 0x14171E)
    public static let surfaceRaised = Color(hex: 0x1A1E27)
    public static let surfaceHover = Color(hex: 0x222733)

    // Borders: Subtle hairline structure
    public static let border = Color.white.opacity(0.07)
    public static let borderHighlight = Color.white.opacity(0.14)

    // Text hierarchy
    public static let text = Color(hex: 0xF8FAFC)
    public static let textMuted = Color(hex: 0x94A3B8)
    public static let textFaint = Color(hex: 0x64748B)

    // Accents
    public static let emerald = Color(hex: 0x10B981)
    public static let emeraldGlow = Color(hex: 0x059669)
    public static let goldLotus = Color(hex: 0xEAB308)
    public static let phosphorCyan = Color(hex: 0x38BDF8)
    public static let coralOrange = Color(hex: 0xFB923C)
    public static let alertRed = Color(hex: 0xEF4444)

    // Semantic status
    public static let ok = Color(hex: 0x10B981)
    public static let warn = Color(hex: 0xF59E0B)
    public static let fault = Color(hex: 0xEF4444)
    public static let info = Color(hex: 0x94A3B8)

    // Backward compatibility aliases
    public static var canvasAsphalt: Color { bg }
    public static var panelElevated: Color { surface }
    public static var panelWell: Color { surfaceRaised }
    public static var borderMachined: Color { border }
    public static var skodaGreen: Color { emerald }
    public static var busCyan: Color { phosphorCyan }
    public static var tripwireAmber: Color { warn }
    public static var textPrimary: Color { text }
}

public extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

// MARK: - Intelligence Card Modifier (12pt continuous corner radius with subtle border)

public struct IntelligenceCardModifier: ViewModifier {
    var borderOpacity: Double = 0.07

    public func body(content: Content) -> some View {
        content
            .background(MayaTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.white.opacity(borderOpacity), lineWidth: 1)
            )
    }
}

public extension View {
    func intelligenceCard(borderOpacity: Double = 0.07) -> some View {
        modifier(IntelligenceCardModifier(borderOpacity: borderOpacity))
    }

    func quietPanel() -> some View {
        modifier(IntelligenceCardModifier())
    }

    func cockpitCard(isWarning: Bool = false) -> some View {
        modifier(IntelligenceCardModifier(borderOpacity: isWarning ? 0.35 : 0.07))
    }
}

// MARK: - Compatibility Aliases & Stubs

public struct GhostButtonStyle: ButtonStyle {
    public var isMuted: Bool = false

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(configuration.isPressed ? MayaTheme.textFaint : (isMuted ? MayaTheme.textMuted : MayaTheme.text))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(configuration.isPressed ? MayaTheme.surfaceRaised : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(MayaTheme.border, lineWidth: 1)
            )
    }
}

public struct QuietAppHeader: View {
    public init() {}
    public var body: some View { EmptyView() }
}

public struct SafetyTripwireHeader: View {
    public init() {}
    public var body: some View { EmptyView() }
}

// MARK: - Sidebar Item System Icons

public extension SidebarItem {
    var iconName: String {
        switch self {
        case .overview: return "house.fill"
        case .health: return "heart.fill"
        case .liveData: return "waveform.path.ecg"
        case .faults: return "stethoscope"
        case .modules: return "cpu"
        case .features: return "slider.horizontal.3"
        case .changes: return "clock.arrow.circlepath"
        case .research: return "lightbulb.fill"
        case .maintenance: return "wrench.and.screwdriver.fill"
        case .replay: return "play.rectangle.fill"
        case .settings: return "gearshape.fill"
        }
    }

    var displayLabel: String {
        switch self {
        case .overview: return "Home"
        case .health: return "Health"
        case .liveData: return "Live Data"
        case .faults: return "Diagnostics"
        case .modules: return "Modules"
        case .features: return "Features"
        case .changes: return "Changes"
        case .research: return "Insights"
        case .maintenance: return "Maintenance"
        case .replay: return "Replay Lab"
        case .settings: return "Settings"
        }
    }
}
