import SwiftUI

/// The Maya lotus as a stroked path: a centre petal and two side petals from one base point.
public struct LotusShape: Shape {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        let width = rect.width
        let height = rect.height
        let center = rect.midX
        let base = rect.maxY - height * 0.1
        // Centre petal.
        path.move(to: CGPoint(x: center, y: base))
        path.addQuadCurve(to: CGPoint(x: center, y: rect.minY), control: CGPoint(x: center - width * 0.2, y: base - height * 0.55))
        path.addQuadCurve(to: CGPoint(x: center, y: base), control: CGPoint(x: center + width * 0.2, y: base - height * 0.55))
        // Left petal.
        path.move(to: CGPoint(x: center, y: base))
        path.addQuadCurve(to: CGPoint(x: rect.minX + width * 0.12, y: rect.minY + height * 0.28), control: CGPoint(x: center - width * 0.42, y: base - height * 0.36))
        path.addQuadCurve(to: CGPoint(x: center, y: base), control: CGPoint(x: center - width * 0.14, y: base - height * 0.30))
        // Right petal.
        path.move(to: CGPoint(x: center, y: base))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - width * 0.12, y: rect.minY + height * 0.28), control: CGPoint(x: center + width * 0.14, y: base - height * 0.30))
        path.addQuadCurve(to: CGPoint(x: center, y: base), control: CGPoint(x: center + width * 0.42, y: base - height * 0.36))
        return path
    }
}

/// Maya's presence. A small gold lotus, never a gradient blob or an avatar (PRD §9.1).
public struct LotusGlyph: View {
    public enum Mood: Equatable, Sendable {
        /// Settled, gold.
        case present
        /// Breathing 0.7↔1 over 2.4 s while Maya is working.
        case working
        /// Dimmed: the core is unreachable.
        case absent
    }

    private let size: CGFloat
    private let mood: Mood
    private let drawsIn: Bool
    private let moment: String?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var trim: CGFloat = 1
    @State private var breath = false

    /// `drawsIn` traces the stroke 0→1 over 900 ms on appear (PRD §10.4). With a
    /// `moment` key it plays once per launch, not on every return to the screen.
    public init(size: CGFloat = 16, mood: Mood = .present, drawsIn: Bool = false, moment: String? = nil) {
        self.size = size
        self.mood = mood
        self.drawsIn = drawsIn
        self.moment = moment
    }

    public var body: some View {
        let palette = MayaPalette(colorScheme)
        let color = mood == .absent ? palette.faint : palette.lotus
        LotusShape()
            .trim(from: 0, to: trim)
            .stroke(color, style: StrokeStyle(lineWidth: max(1, size / 12), lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size * 0.86)
            .shadow(color: mood == .absent ? .clear : palette.lotus.opacity(colorScheme == .dark ? 0.45 : 0.2), radius: size / 5)
            .opacity(mood == .working && breath ? 0.7 : 1)
            .onAppear {
                if drawsIn, !reduceMotion, moment.map(MomentLedger.claim) ?? true {
                    trim = 0
                    withAnimation(.easeInOut(duration: 0.9)) { trim = 1 }
                }
                updateBreath()
            }
            .onChange(of: mood) { _, _ in updateBreath() }
            .accessibilityHidden(true)
    }

    private func updateBreath() {
        guard mood == .working, !reduceMotion else {
            breath = false
            return
        }
        withAnimation(MayaMotion.breathe) { breath = true }
    }
}
