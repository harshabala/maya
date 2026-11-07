import SwiftUI

/// A panel: surface, a 1 px lit top edge, a hairline, and a soft ambient shadow (PRD §10.1).
/// Depth comes from light, not from borders, so panels read as objects rather than boxes.
public struct Card<Content: View>: View {
    public enum Role {
        case control, card, hero
        var radius: CGFloat {
            switch self {
            case .control: return MayaRadius.control
            case .card: return MayaRadius.card
            case .hero: return MayaRadius.hero
            }
        }
    }

    private let role: Role
    private let content: Content
    @Environment(\.colorScheme) private var colorScheme

    public init(role: Role = .card, @ViewBuilder content: () -> Content) {
        self.role = role
        self.content = content()
    }

    public var body: some View {
        let palette = MayaPalette(colorScheme)
        let shape = RoundedRectangle(cornerRadius: role.radius, style: .continuous)
        content
            .background {
                shape.fill(
                    LinearGradient(
                        colors: [palette.surface, palette.surface.opacity(colorScheme == .dark ? 0.82 : 0.96)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
            .clipShape(shape)
            .overlay {
                // Lit top edge fading into the hairline: the panel catches light from above.
                shape.strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: palette.lip, location: 0),
                            .init(color: palette.hairline, location: 0.35),
                            .init(color: palette.hairline, location: 1),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
            }
            .shadow(color: palette.shadow.color, radius: palette.shadow.radius, y: palette.shadow.y)
    }
}

/// Floor behind the main canvas: the background with a faint warm glow high in the frame.
public struct AmbientBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        let palette = MayaPalette(colorScheme)
        GeometryReader { geo in
            ZStack {
                palette.background
                RadialGradient(
                    colors: [palette.glow, .clear],
                    center: UnitPoint(x: 0.32, y: 0.0),
                    startRadius: 0,
                    endRadius: max(geo.size.width, geo.size.height) * 0.7
                )
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
