import SwiftUI

/// Two to four options in a recessed track. The selected thumb slides between them.
public struct SegmentedPill<Option: Hashable>: View {
    private let options: [Option]
    private let title: (Option) -> String
    @Binding private var selection: Option
    @Namespace private var thumb
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        _ options: [Option],
        selection: Binding<Option>,
        title: @escaping (Option) -> String
    ) {
        self.options = options
        self._selection = selection
        self.title = title
    }

    public var body: some View {
        let palette = MayaPalette(colorScheme)
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                let selected = option == selection
                Button {
                    withAnimation(MayaMotion.choose(MayaMotion.pill, reduceMotion: reduceMotion)) {
                        selection = option
                    }
                } label: {
                    Text(title(option))
                        .font(MayaType.bodyEmphasis)
                        .foregroundStyle(selected ? palette.text : palette.muted)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, MayaSpace.s12)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: MayaRadius.control - 2, style: .continuous)
                                    .fill(palette.raised)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: MayaRadius.control - 2, style: .continuous)
                                            .strokeBorder(palette.hairline, lineWidth: 1)
                                    )
                                    .matchedGeometryEffect(id: "thumb", in: thumb)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(palette.background, in: RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
    }
}
