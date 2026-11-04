import SwiftUI

public struct SectionHeader: View {
    private let title: String
    private let subtitle: String?
    private let systemImage: String?
    @Environment(\.colorScheme) private var colorScheme

    public init(_ title: String, subtitle: String? = nil, systemImage: String? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
    }

    public var body: some View {
        let palette = MayaPalette(colorScheme)
        HStack(alignment: .firstTextBaseline, spacing: MayaSpace.s8) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(palette.muted)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(MayaType.caption)
                    .foregroundStyle(palette.muted)
                if let subtitle {
                    Text(subtitle)
                        .font(MayaType.caption)
                        .foregroundStyle(palette.faint)
                }
            }
            Spacer(minLength: 0)
        }
    }
}
