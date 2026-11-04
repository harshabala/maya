import MayaKit
import SwiftUI

public struct StateChip: View {
    private let state: ReadingState
    @Environment(\.colorScheme) private var colorScheme

    public init(_ state: ReadingState) {
        self.state = state
    }

    public var body: some View {
        let palette = MayaPalette(colorScheme)
        let color = MayaPalette.status(state)
        Text(title)
            .font(MayaType.caption)
            .foregroundStyle(color)
            .padding(.horizontal, MayaSpace.s8)
            .padding(.vertical, MayaSpace.s4)
            .background(color.opacity(0.14))
            .clipShape(RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous)
                    .stroke(palette.hairline, lineWidth: 1)
            )
            .accessibilityLabel("State \(title)")
    }

    private var title: String {
        switch state {
        case .ok: return "Ok"
        case .watch: return "Watch"
        case .outOfRange: return "Out of range"
        case .fault: return "Fault"
        case .inactive: return "Inactive"
        case .unknown: return "Unknown"
        }
    }
}
