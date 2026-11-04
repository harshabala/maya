import MayaKit
import MayaUI
import SwiftUI

struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var selectionPill

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let entries = SidebarItem.sidebarEntries(developerMode: model.developerMode)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: MayaSpace.s8) {
                LotusMark()
                    .stroke(palette.lotus, lineWidth: 1.2)
                    .frame(width: 16, height: 14)
                Text("Maya")
                    .font(MayaType.headline)
                    .foregroundStyle(palette.text)
                Spacer()
            }
            .padding(.horizontal, MayaSpace.s16)
            .padding(.top, MayaSpace.s16)
            .padding(.bottom, MayaSpace.s12)
            Rectangle().fill(palette.hairline).frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                        if !entry.section.isEmpty, index == 0 || entries[index - 1].section != entry.section {
                            Text(entry.section)
                                .font(MayaType.caption)
                                .foregroundStyle(palette.faint)
                                .padding(.horizontal, MayaSpace.s8)
                                .padding(.top, MayaSpace.s12)
                        }
                        sidebarButton(entry.item, palette: palette)
                    }
                }
                .padding(MayaSpace.s8)
            }
            vehicleCard(palette)
        }
        .background(palette.background)
        .overlay(alignment: .trailing) {
            Rectangle().fill(palette.hairline).frame(width: 1)
        }
    }

    private func sidebarButton(_ item: SidebarItem, palette: MayaPalette) -> some View {
        let selected = model.selection == item
        return Button {
            model.selection = item
        } label: {
            HStack(spacing: MayaSpace.s8) {
                Image(systemName: item.iconName)
                    .font(.system(size: 13))
                    .frame(width: 16, height: 16)
                    .foregroundStyle(selected ? palette.lotus : palette.muted)
                Text(item.displayLabel)
                    .font(MayaType.body)
                    .foregroundStyle(selected ? palette.text : palette.muted)
                Spacer()
            }
            .padding(.horizontal, MayaSpace.s8)
            .frame(height: 32)
            .background {
                if selected {
                    Color.clear
                        .mayaSelectionChrome(isSelected: true)
                        .matchedGeometryEffect(id: "sidebar-selection", in: selectionPill)
                }
            }
            .animation(.snappy(duration: 0.18), value: model.selection)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Navigate to \(item.displayLabel)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func vehicleCard(_ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: MayaSpace.s8) {
            Rectangle().fill(palette.hairline).frame(height: 1)
            ValueView(reading: model.nicknameReading, label: "Vehicle", scale: .inline)
            if model.modelYearReading.isAvailable || model.platformReading.isAvailable {
                HStack(spacing: MayaSpace.s8) {
                    if model.modelYearReading.isAvailable {
                        Text(model.modelYearReading.displayText)
                            .font(MayaType.caption)
                            .foregroundStyle(palette.muted)
                    }
                    if model.platformReading.isAvailable {
                        Text(model.platformReading.displayText)
                            .font(MayaType.caption)
                            .foregroundStyle(palette.muted)
                    }
                }
            }
            Text(model.connectionPillLabel)
                .font(MayaType.caption)
                .foregroundStyle(palette.text)
                .padding(.horizontal, MayaSpace.s8)
                .padding(.vertical, MayaSpace.s4)
                .background(palette.raised)
                .clipShape(Capsule())
                .accessibilityLabel("Connection, \(model.connectionPillLabel)")
        }
        .padding(MayaSpace.s12)
    }
}
