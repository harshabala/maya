import SwiftUI

/// A quiet placeholder with a low-contrast shimmer: 1.2 s linear, 4 % (PRD §11).
/// Reduce Motion keeps the block and drops the sweep.
public struct SkeletonBlock: View {
    private let height: CGFloat
    private let radius: CGFloat
    @State private var phase: CGFloat = -1
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(height: CGFloat = 16, radius: CGFloat = MayaRadius.control) {
        self.height = height
        self.radius = radius
    }

    public var body: some View {
        let palette = MayaPalette(colorScheme)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape
            .fill(palette.surface)
            .overlay {
                GeometryReader { geo in
                    LinearGradient(
                        colors: [.clear, palette.text.opacity(0.04), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: geo.size.width * 0.6)
                    .offset(x: phase * geo.size.width)
                }
                .clipShape(shape)
            }
            .overlay(shape.strokeBorder(palette.hairline, lineWidth: 1))
            .frame(height: height)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) { phase = 1.4 }
            }
            .accessibilityLabel("Loading")
    }
}
