import SwiftUI

/// Pulses twice, then holds still (PRD §11: "Faults pulse twice, then hold").
/// For states that must register, like a safety halt, without nagging afterwards.
/// Reduce Motion: no scale; one gentle opacity dip instead.
struct PulseTwice: ViewModifier {
    var trigger: String
    @State private var raised = false
    @State private var dimmed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(raised ? 1.06 : 1)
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

public extension View {
    /// Two pulses when `trigger` changes, then still.
    func pulseTwice(on trigger: String) -> some View {
        modifier(PulseTwice(trigger: trigger))
    }

    /// Enter after `index` earlier siblings (40 ms each, capped at six).
    func inOrderEntrance(_ index: Int) -> some View {
        modifier(InOrderEntrance(index: index))
    }
}

/// A plain button that confirms a press: scale 0.97 over 150 ms, matching the
/// Quiet and Lotus styles. For bespoke buttons that draw their own chrome.
public struct PressableButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? 0.97 : 1))
            .animation(MayaMotion.choose(MayaMotion.hover, reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}
