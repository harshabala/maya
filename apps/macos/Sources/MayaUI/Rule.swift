import SwiftUI

/// The 1 px divider used between rows and regions.
public struct Rule: View {
    private let axis: Axis
    @Environment(\.colorScheme) private var colorScheme

    public init(_ axis: Axis = .horizontal) {
        self.axis = axis
    }

    public var body: some View {
        Rectangle()
            .fill(MayaPalette(colorScheme).hairline)
            .frame(width: axis == .vertical ? 1 : nil, height: axis == .horizontal ? 1 : nil)
            .accessibilityHidden(true)
    }
}

/// Rows with a rule between each pair, and none after the last.
public struct RuledRows<Item: Identifiable, Row: View>: View {
    private let items: [Item]
    private let row: (Item) -> Row

    public init(_ items: [Item], @ViewBuilder row: @escaping (Item) -> Row) {
        self.items = items
        self.row = row
    }

    public var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 { Rule() }
                row(item)
            }
        }
    }
}
