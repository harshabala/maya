import MayaKit
import SwiftUI

/// One choice in a wrapping row: an icon, words, and an optional count.
public struct ChoiceChip: View {
    private let title: String
    private let icon: IconName
    private let count: Int?
    private let selected: Bool
    private let working: Bool
    private let action: () -> Void
    @State private var hovering = false
    @Environment(\.colorScheme) private var colorScheme

    /// `working` swaps the icon for the breathing lotus while the choice is being carried out.
    public init(
        _ title: String, icon: IconName, count: Int? = nil,
        selected: Bool, working: Bool = false, action: @escaping () -> Void
    ) {
        self.title = title
        self.icon = icon
        self.count = count
        self.selected = selected
        self.working = working
        self.action = action
    }

    public var body: some View {
        let palette = MayaPalette(colorScheme)
        Button(action: action) {
            HStack(spacing: 6) {
                Group {
                    if working {
                        LotusGlyph(size: 13, mood: .working)
                    } else {
                        Icon(icon, size: 14)
                            .foregroundStyle(selected ? palette.lotus : palette.faint)
                    }
                }
                .frame(width: 14, height: 14)
                Text(title)
                if let count {
                    Text("\(count)")
                        .monospacedDigit()
                        .foregroundStyle(palette.faint)
                        .contentTransition(.numericText())
                }
            }
            .font(MayaType.body)
            .foregroundStyle(selected ? palette.text : palette.muted)
            .padding(.horizontal, MayaSpace.s12)
            .frame(height: 28)
            .background(selected ? palette.lotusSoft : (hovering ? palette.hover : palette.raised), in: Capsule(style: .circular))
            .overlay(Capsule(style: .circular).strokeBorder(selected ? palette.lotus.opacity(0.4) : palette.hairline, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(PressableButtonStyle())
        .onHover { hovering = $0 }
        .animation(MayaMotion.hover, value: hovering)
        .accessibilityLabel(count.map { "\(title), \($0)" } ?? title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
