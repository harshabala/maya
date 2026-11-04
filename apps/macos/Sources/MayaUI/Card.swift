import SwiftUI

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
            .background(palette.surface)
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(palette.lip)
                    .frame(height: 1)
            }
            .clipShape(shape)
            .overlay(shape.stroke(palette.hairline, lineWidth: 1))
            .shadow(color: palette.shadow.color, radius: palette.shadow.radius, y: palette.shadow.y)
    }
}
