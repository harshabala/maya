import SwiftUI

/// A section that sits on the floor rather than in a box: a sentence-case title, a
/// hairline running out to the right edge, an optional accessory, then the content.
/// Use it for everything that is not the page's one object, so a page has a single
/// focal point instead of a grid of identical cards.
public struct QuietSection<Accessory: View, Content: View>: View {
    private let title: String
    private let subtitle: String?
    private let accessory: Accessory
    private let content: Content
    @Environment(\.colorScheme) private var colorScheme

    public init(
        _ title: String,
        subtitle: String? = nil,
        @ViewBuilder accessory: () -> Accessory,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.accessory = accessory()
        self.content = content()
    }

    public var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(alignment: .leading, spacing: MayaSpace.s12) {
            VStack(alignment: .leading, spacing: MayaSpace.s4) {
                HStack(alignment: .center, spacing: MayaSpace.s12) {
                    Text(title)
                        .font(MayaType.headline)
                        .foregroundStyle(palette.text)
                        .fixedSize()
                    Rectangle()
                        .fill(palette.hairline)
                        .frame(height: 1)
                        .frame(maxWidth: .infinity)
                    accessory
                }
                if let subtitle {
                    Text(subtitle)
                        .font(MayaType.caption)
                        .foregroundStyle(palette.faint)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

public extension QuietSection where Accessory == EmptyView {
    init(_ title: String, subtitle: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(title, subtitle: subtitle, accessory: { EmptyView() }, content: content)
    }
}
