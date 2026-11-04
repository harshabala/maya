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
        content
            .background(palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: role.radius, style: .continuous))
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(palette.lip)
                    .frame(height: 1)
            }
            .overlay(
                RoundedRectangle(cornerRadius: role.radius, style: .continuous)
                    .stroke(palette.hairline, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.35), radius: 24, y: 8)
    }
}
