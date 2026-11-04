import SwiftUI

/// A quiet placeholder. Shimmer is motion, and motion is a later task.
public struct SkeletonBlock: View {
    private let height: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    public init(height: CGFloat = 16) {
        self.height = height
    }

    public var body: some View {
        let palette = MayaPalette(colorScheme)
        RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous)
            .fill(palette.hover)
            .frame(height: height)
            .accessibilityLabel("Loading")
    }
}
