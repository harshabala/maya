import MayaKit
import SwiftUI

// MARK: - Tactile MQB Telemetry / Precision Avionics Design System

public enum MayaTheme {
    /// Dark asphalt canvas (#0C0E11)
    public static let canvasAsphalt = Color(red: 12 / 255.0, green: 14 / 255.0, blue: 17 / 255.0)

    /// Elevated panel surfaces (#15181D)
    public static let panelElevated = Color(red: 21 / 255.0, green: 24 / 255.0, blue: 29 / 255.0)

    /// Recessed telemetry well surface (#0E1015)
    public static let panelWell = Color(red: 14 / 255.0, green: 16 / 255.0, blue: 21 / 255.0)

    /// Machined border strokes (#2A3039)
    public static let borderMachined = Color(red: 42 / 255.0, green: 48 / 255.0, blue: 57 / 255.0)

    /// Škoda Rally Green (#00E598)
    public static let skodaGreen = Color(red: 0 / 255.0, green: 229 / 255.0, blue: 152 / 255.0)

    /// Phosphor Cyan (#38BDF8)
    public static let phosphorCyan = Color(red: 56 / 255.0, green: 189 / 255.0, blue: 248 / 255.0)

    /// Color-coded arbitration IDs & bus signals (#38BDF8)
    public static let busCyan = Color(red: 56 / 255.0, green: 189 / 255.0, blue: 248 / 255.0)

    /// Safety Tripwire Amber (#F59E0B)
    public static let tripwireAmber = Color(red: 245 / 255.0, green: 158 / 255.0, blue: 11 / 255.0)

    /// Alert Red (#EF4444)
    public static let alertRed = Color(red: 239 / 255.0, green: 68 / 255.0, blue: 68 / 255.0)

    /// Muted Text (#94A3B8)
    public static let textMuted = Color(red: 148 / 255.0, green: 163 / 255.0, blue: 184 / 255.0)

    /// High-contrast Primary Text (#F8FAFC)
    public static let textPrimary = Color(red: 248 / 255.0, green: 250 / 255.0, blue: 252 / 255.0)
}

// MARK: - Cockpit Card Modifier

public struct CockpitCardModifier: ViewModifier {
    public var isWarning: Bool

    public init(isWarning: Bool = false) {
        self.isWarning = isWarning
    }

    public func body(content: Content) -> some View {
        content
            .padding(16)
            .background(MayaTheme.panelElevated)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(
                        isWarning ? MayaTheme.tripwireAmber.opacity(0.85) : MayaTheme.borderMachined,
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.35), radius: 6, x: 0, y: 3)
    }
}

public extension View {
    func cockpitCard(isWarning: Bool = false) -> some View {
        modifier(CockpitCardModifier(isWarning: isWarning))
    }
}

// MARK: - Tripwire Status Pill

public struct TripwirePill: View {
    public let label: String
    public let systemImage: String
    public let color: Color

    public init(label: String, systemImage: String, color: Color) {
        self.label = label
        self.systemImage = systemImage
        self.color = color
    }

    public var body: some View {
        HStack(spacing: 5) {
            Image(systemName: systemImage)
                .font(.system(size: 9, weight: .bold))
            Text(label)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(color.opacity(0.12))
        .foregroundStyle(color)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(color.opacity(0.35), lineWidth: 1)
        )
    }
}

// MARK: - Safety Tripwire Header HUD

public struct SafetyTripwireHeader: View {
    @Environment(AppModel.self) private var model
    @State private var isPulsing: Bool = false

    public init() {}

    public var body: some View {
        HStack(spacing: 12) {
            // Pulsing green/amber beacon HUD element
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .stroke(beaconColor.opacity(isPulsing ? 0.05 : 0.6), lineWidth: isPulsing ? 6 : 2)
                        .scaleEffect(isPulsing ? 1.7 : 1.0)
                        .frame(width: 10, height: 10)
                    Circle()
                        .fill(beaconColor)
                        .frame(width: 8, height: 8)
                }
                .onAppear {
                    withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                        isPulsing = true
                    }
                }

                Text("TRIPWIRE HUD")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(MayaTheme.textMuted)
            }
            .padding(.trailing, 4)

            // Bold status pills
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    TripwirePill(
                        label: "HARDWARE TRIPWIRE ACTIVE",
                        systemImage: "shield.checkered",
                        color: MayaTheme.tripwireAmber
                    )
                    TripwirePill(
                        label: "STRICT OBSERVER MODE",
                        systemImage: "eye.fill",
                        color: MayaTheme.skodaGreen
                    )
                    TripwirePill(
                        label: "TX CAPABILITY: DISABLED",
                        systemImage: "bolt.slash.fill",
                        color: MayaTheme.alertRed
                    )
                    TripwirePill(
                        label: "BUS MODE: OBSERVER",
                        systemImage: "network",
                        color: MayaTheme.phosphorCyan
                    )
                }
            }

            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(MayaTheme.panelElevated)
        .overlay(
            Rectangle()
                .frame(height: 1)
                .foregroundStyle(MayaTheme.borderMachined),
            alignment: .bottom
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Hardware Tripwire HUD: Active. Strict observer mode. Transmit capability disabled. Bus observer.")
        .accessibilityAddTraits(.isHeader)
    }

    private var beaconColor: Color {
        if model.transmitting || model.writeCapable {
            return MayaTheme.alertRed
        }
        if model.isConnected {
            return MayaTheme.skodaGreen
        }
        return MayaTheme.tripwireAmber
    }
}

// MARK: - Sidebar Item System Icons

public extension SidebarItem {
    var iconName: String {
        switch self {
        case .overview: return "gauge.with.needle"
        case .health: return "heart.text.square"
        case .liveData: return "waveform.path.ecg"
        case .faults: return "exclamationmark.triangle"
        case .modules: return "cpu"
        case .features: return "slider.horizontal.3"
        case .changes: return "clock.arrow.circlepath"
        case .research: return "text.magnifyingglass"
        case .maintenance: return "wrench.and.screwdriver"
        case .replay: return "play.rectangle"
        case .settings: return "gearshape"
        }
    }
}
