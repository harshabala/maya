import MayaKit
import MayaUI
import SwiftUI

/// The frame every page shares: the same gutters, the same measure, the same heading.
enum PageLayout {
    static let gutter = MayaSpace.s32
    static let measure: CGFloat = 1080
}

/// A page's title, one or two sentences on what it shows, and an optional status at the end.
struct PageHeader<Accessory: View>: View {
    var item: SidebarItem
    var subtitle: String
    @ViewBuilder var accessory: Accessory
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: MayaSpace.s8) {
                Text(item.displayLabel)
                    .font(MayaType.title)
                    .foregroundStyle(palette.text)
                    .fixedSize()
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: MayaSpace.s16)
                accessory
            }
            .frame(minHeight: 28)
            Text(subtitle)
                .font(MayaType.body)
                .lineSpacing(3)
                .foregroundStyle(palette.muted)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 640, alignment: .leading)
        }
    }
}

struct Page<Accessory: View, Content: View>: View {
    var item: SidebarItem
    var subtitle: String
    @ViewBuilder var accessory: Accessory
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MayaSpace.s24) {
                PageHeader(item: item, subtitle: subtitle) { accessory }
                content
            }
            .pageFrame()
        }
    }
}

extension Page where Accessory == EmptyView {
    init(item: SidebarItem, subtitle: String, @ViewBuilder content: () -> Content) {
        self.init(item: item, subtitle: subtitle, accessory: { EmptyView() }, content: content)
    }
}

extension View {
    func pageFrame() -> some View {
        padding(.horizontal, PageLayout.gutter)
            .padding(.vertical, MayaSpace.s24)
            .frame(maxWidth: PageLayout.measure, alignment: .leading)
            .frame(maxWidth: .infinity)
    }
}
