import MayaKit
import SwiftUI

/// State in words with a matching dot. Colour never stands alone (PRD §12).
public struct StateChip: View {
    private let state: ReadingState

    public init(_ state: ReadingState) {
        self.state = state
    }

    public var body: some View {
        StatusCapsule(title, tone: MayaTone(state))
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
