import MayaKit
import SwiftUI

/// State in words with a matching dot. Colour never stands alone (PRD §12).
public struct StateChip: View {
    private let state: ReadingState
    @Environment(\.colorScheme) private var colorScheme

    public init(_ state: ReadingState) {
        self.state = state
    }

    public var body: some View {
        let color = MayaPalette.status(state)
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(title)
                .font(MayaType.caption)
                .foregroundStyle(color)
        }
        .padding(.horizontal, MayaSpace.s8)
        .padding(.vertical, 3)
        .background(color.opacity(colorScheme == .dark ? 0.12 : 0.14), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("State \(title)")
    }

    var title: String {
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
