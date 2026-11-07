import SwiftUI

/// First-load entrance from PRD §11: opacity plus a 6 pt rise, staggered 30 ms,
/// capped at six steps so long pages never feel slow. Reduce Motion fades only.
struct StaggeredAppear: ViewModifier {
    var index: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 6)
            .onAppear {
                let delay = Double(min(index, 5)) * 0.03
                withAnimation(reduceMotion ? MayaMotion.fade : MayaMotion.screen.delay(delay)) {
                    shown = true
                }
            }
    }
}

public extension View {
    func mayaAppear(_ index: Int) -> some View {
        modifier(StaggeredAppear(index: index))
    }
}
