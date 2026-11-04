import SwiftUI

public struct EmptyState: View {
    private let reason: String
    private let actionTitle: String?
    private let action: (() -> Void)?
    @Environment(\.colorScheme) private var colorScheme

    public init(reason: String, actionTitle: String? = nil, action: (() -> Void)? = nil) {
        self.reason = reason
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(alignment: .leading, spacing: MayaSpace.s12) {
            Text(reason)
                .font(MayaType.body)
                .foregroundStyle(palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(LotusButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MayaSpace.s16)
    }
}
