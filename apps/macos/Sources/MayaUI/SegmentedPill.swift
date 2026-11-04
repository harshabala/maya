import SwiftUI

public struct SegmentedPill<Option: Hashable>: View {
    private let options: [Option]
    private let title: (Option) -> String
    @Binding private var selection: Option
    @Environment(\.colorScheme) private var colorScheme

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
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let selected = option == selection
                Button {
                    selection = option
                } label: {
                    Text(title(option))
                        .font(MayaType.code)
                        .foregroundStyle(selected ? palette.lotus : palette.faint)
                        .padding(.horizontal, MayaSpace.s8)
                        .padding(.vertical, MayaSpace.s4)
                        .background(selected ? palette.hover : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous)
                .stroke(palette.hairline, lineWidth: 1)
        )
    }
}
