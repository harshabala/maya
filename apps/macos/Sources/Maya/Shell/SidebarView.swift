import MayaKit
import MayaUI
import SwiftUI

struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selectionPill

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let entries = SidebarItem.sidebarEntries(developerMode: model.developerMode)
        VStack(alignment: .leading, spacing: 0) {
            vehicle(palette)
            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                        if !entry.section.isEmpty, index == 0 || entries[index - 1].section != entry.section {
                            Text(entry.section)
                                .font(MayaType.legend)
                                .foregroundStyle(palette.faint)
                                .padding(.horizontal, MayaSpace.s8)
                                .padding(.top, MayaSpace.s16)
                                .padding(.bottom, MayaSpace.s4)
                        }
                        if entry.section.isEmpty, index > 0, entries[index - 1].section != "" {
                            Spacer().frame(height: MayaSpace.s16)
                        }
                        sidebarButton(entry.item, palette: palette)
                            .transition(MayaMotion.rise(reduceMotion, by: 4))
                    }
                }
                .padding(.horizontal, MayaSpace.s8)
                // Turning Developer mode on or off adds or removes Replay Lab smoothly.
                .animation(MayaMotion.choose(MayaMotion.screen, reduceMotion: reduceMotion), value: model.developerMode)
            }
        }
        .background(palette.chrome)
    }

    private func sidebarButton(_ item: SidebarItem, palette: MayaPalette) -> some View {
        let selected = model.selection == item
        return Button {
            withAnimation(MayaMotion.choose(MayaMotion.pill, reduceMotion: reduceMotion)) {
                model.selection = item
            }
        } label: {
            HStack(spacing: 10) {
                Icon(item.icon)
                    .foregroundStyle(selected ? palette.lotus : palette.muted)
                Text(item.displayLabel)
                    .font(MayaType.body)
                    .foregroundStyle(selected ? palette.text : palette.muted)
                Spacer()
            }
            .padding(.horizontal, MayaSpace.s8)
            .frame(height: 30)
            .background {
                if selected {
                    Color.clear.mayaSelectionChrome(isSelected: true)
                        .matchedGeometryEffect(id: "sidebar-selection", in: selectionPill)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .mayaHover()
        .accessibilityLabel(item.displayLabel)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// Maya is the car, so the mark, the name and the vehicle are one thing, said once.
    private func vehicle(_ palette: MayaPalette) -> some View {
        Button {
            model.inspect(.profile(.nickname), label: "Vehicle")
        } label: {
            HStack(spacing: 10) {
                LotusGlyph(size: 22, mood: model.coreOffline ? .absent : .present, drawsIn: true, moment: "lotus.sidebar")
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.nicknameReading.isAvailable ? model.nicknameReading.displayText : "Maya")
                        .font(MayaType.headline)
                        .foregroundStyle(palette.text)
                    Text(vehicleLine ?? "No vehicle profile")
                        .font(MayaType.caption)
                        .foregroundStyle(palette.faint)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(MayaSpace.s8)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .mayaHover()
        .padding(.horizontal, MayaSpace.s8)
        .padding(.bottom, MayaSpace.s8)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the inspector")
    }

    /// "2018 Skoda Octavia" from whatever the profile has; nothing when it is missing.
    private var vehicleLine: String? {
        let parts = [model.modelYearReading, model.makeReading, model.modelReading]
            .filter(\.isAvailable)
            .map(\.displayText)
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
}
