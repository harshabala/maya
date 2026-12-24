import SwiftUI

/// A panel. A `card` is a flat surface with a hairline. The `hero`, at most one on a page,
/// also has a lit top edge and an ambient shadow, so it reads as the one raised object.
public struct Card<Content: View>: View {
    public enum Role {
        case card, hero
        var radius: CGFloat {
            switch self {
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
        let lit = role == .hero
        content
            .background(palette.surface, in: shape)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: lit ? palette.lip : palette.hairline, location: 0),
                            .init(color: palette.hairline, location: 0.35),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
            }
            .shadow(color: lit ? palette.shadow.color : .clear, radius: palette.shadow.radius, y: palette.shadow.y)
    }
}
