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
            HStack(spacing: MayaSpace.s8) {
                LotusGlyph(size: 18, mood: model.coreOffline ? .absent : .present, drawsIn: true, moment: "lotus.sidebar")
                Text("Maya")
                    .font(.system(size: 15, weight: .semibold))
                    .tracking(0.2)
                    .foregroundStyle(palette.text)
                Spacer()
            }
            .padding(.horizontal, MayaSpace.s16)
            .padding(.top, MayaSpace.s8)
            .padding(.bottom, MayaSpace.s16)
            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                        if !entry.section.isEmpty, index == 0 || entries[index - 1].section != entry.section {
                            Text(entry.section)
                                .font(MayaType.caption)
                                .foregroundStyle(palette.faint)
                                .padding(.horizontal, MayaSpace.s12)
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
            vehicleCard(palette)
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
                Image(systemName: item.iconName)
                    .font(.system(size: 13, weight: .regular))
                    .symbolRenderingMode(.monochrome)
                    .frame(width: 18, height: 18)
                    .foregroundStyle(selected ? palette.lotus : palette.faint)
                Text(item.displayLabel)
                    .font(selected ? MayaType.bodyEmphasis : MayaType.body)
                    .foregroundStyle(selected ? palette.text : palette.muted)
                Spacer()
            }
            .padding(.horizontal, MayaSpace.s8)
            .frame(height: 30)
            .background {
                if selected {
                    ZStack(alignment: .leading) {
                        Color.clear.mayaSelectionChrome(isSelected: true)
                        Capsule()
                            .fill(palette.lotus)
                            .frame(width: 2.5, height: 14)
                            .shadow(color: palette.lotus.opacity(0.6), radius: 4)
                            .offset(x: -MayaSpace.s4)
                    }
                    .matchedGeometryEffect(id: "sidebar-selection", in: selectionPill)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .mayaHover()
        .accessibilityLabel(item.displayLabel)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func vehicleCard(_ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: MayaSpace.s8) {
            HStack(alignment: .firstTextBaseline) {
                Text(model.nicknameReading.isAvailable ? model.nicknameReading.displayText : "No vehicle")
                    .font(MayaType.headline)
                    .foregroundStyle(model.nicknameReading.isAvailable ? palette.text : palette.faint)
                Spacer()
                if model.modelYearReading.isAvailable {
                    Text(model.modelYearReading.displayText)
                        .font(MayaType.caption)
                        .monospacedDigit()
                        .foregroundStyle(palette.faint)
                }
            }
            if let line = vehicleLine {
                Text(line)
                    .font(MayaType.caption)
                    .foregroundStyle(palette.muted)
                    .lineLimit(1)
            }
            StatusCapsule(model.connectionPillLabel, color: connectionColor, pulsing: model.loadedFixtureName != nil)
                .accessibilityLabel("Connection, \(model.connectionPillLabel)")
        }
        .padding(MayaSpace.s12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface.opacity(colorScheme == .dark ? 0.6 : 0.8), in: RoundedRectangle(cornerRadius: MayaRadius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: MayaRadius.card, style: .continuous).strokeBorder(palette.hairline, lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { model.inspect(.profile(.nickname), label: "Vehicle") }
        .padding(MayaSpace.s12)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    /// "Skoda Octavia · MQB" from the profile; nothing when the profile is missing.
    private var vehicleLine: String? {
        let parts = [model.makeReading, model.modelReading, model.platformReading]
            .filter(\.isAvailable)
            .map(\.displayText)
        guard !parts.isEmpty else { return nil }
        let name = parts.prefix(2).joined(separator: " ")
        return parts.count == 3 ? "\(name), \(parts[2])" : name
    }

    private var connectionColor: Color {
        if model.coreOffline { return MayaPalette.fault }
        if model.loadedFixtureName != nil { return MayaPalette.watch }
        return MayaPalette.info
    }
}
