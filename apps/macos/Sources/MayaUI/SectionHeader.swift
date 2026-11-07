import SwiftUI

/// Panel title: one muted SF Symbol, a sentence-case title, an optional subtitle,
/// and an optional trailing accessory (a capsule, a count, an action).
public struct SectionHeader<Accessory: View>: View {
    private let title: String
    private let subtitle: String?
    private let systemImage: String?
    private let accessory: Accessory
    @Environment(\.colorScheme) private var colorScheme

    public init(
        _ title: String,
        subtitle: String? = nil,
        systemImage: String? = nil,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.accessory = accessory()
    }

    public var body: some View {
        let palette = MayaPalette(colorScheme)
        HStack(alignment: .center, spacing: MayaSpace.s8) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(palette.muted)
                    .frame(width: 16)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(MayaType.headline)
                    .foregroundStyle(palette.text)
                if let subtitle {
                    Text(subtitle)
                        .font(MayaType.caption)
                        .foregroundStyle(palette.faint)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: MayaSpace.s8)
            accessory
        }
    }
}

public extension SectionHeader where Accessory == EmptyView {
    init(_ title: String, subtitle: String? = nil, systemImage: String? = nil) {
        self.init(title, subtitle: subtitle, systemImage: systemImage) { EmptyView() }
    }
}
