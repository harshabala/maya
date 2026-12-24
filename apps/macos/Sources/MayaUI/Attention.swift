import SwiftUI

/// Pulses twice, then holds still (PRD §11: "Faults pulse twice, then hold").
/// For states that must register, like a safety halt, without nagging afterwards.
/// Reduce Motion: no scale; one gentle opacity dip instead.
struct PulseTwice: ViewModifier {
    var trigger: String
    var scale: CGFloat
    @State private var raised = false
    @State private var dimmed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(raised ? scale : 1)
            .opacity(dimmed ? 0.6 : 1)
            .task(id: trigger) {
                if reduceMotion {
                    withAnimation(MayaMotion.fade) { dimmed = true }
                    try? await Task.sleep(for: .milliseconds(150))
                    withAnimation(MayaMotion.fade) { dimmed = false }
                    return
                }
                for _ in 0..<2 {
                    withAnimation(MayaMotion.curve(0.22)) { raised = true }
                    try? await Task.sleep(for: .milliseconds(220))
                    withAnimation(MayaMotion.curve(0.22)) { raised = false }
                    try? await Task.sleep(for: .milliseconds(220))
                }
            }
    }
}

/// Items that happen in order appear in order: a 4 pt rise and a fade, 40 ms apart,
/// capped at six steps. Never blocks interaction. Reduce Motion: a plain fade, together.
struct InOrderEntrance: ViewModifier {
    var index: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 4)
            .onAppear {
                let delay = reduceMotion ? 0 : Double(min(index, 5)) * 0.04
                withAnimation((reduceMotion ? MayaMotion.fade : MayaMotion.curve(0.2)).delay(delay)) {
                    shown = true
                }
            }
    }
}

/// Sinks to 0.96 under the pointer and springs back. Reduce Motion: a small dim instead.
struct PressSpring: ViewModifier {
    var pressed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(pressed && !reduceMotion ? 0.96 : 1)
            .opacity(pressed && reduceMotion ? 0.7 : 1)
            .animation(MayaMotion.choose(MayaMotion.press, reduceMotion: reduceMotion), value: pressed)
    }
}

public extension View {
    /// Two pulses when `trigger` changes, then still.
    func pulseTwice(on trigger: String, to scale: CGFloat = 1.12) -> some View {
        modifier(PulseTwice(trigger: trigger, scale: scale))
    }

    /// Enter after `index` earlier siblings (40 ms each, capped at six).
    func inOrderEntrance(_ index: Int) -> some View {
        modifier(InOrderEntrance(index: index))
    }

    /// The one press response, shared by every button.
    func pressSpring(_ pressed: Bool) -> some View {
        modifier(PressSpring(pressed: pressed))
    }
}

/// A plain button that confirms a press: it sinks to 0.96 and springs back, matching the
/// Quiet and Lotus styles. For bespoke buttons that draw their own chrome.
public struct PressableButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .pressSpring(configuration.isPressed)
    }
}
