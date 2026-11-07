import MayaKit
import MayaUI
import SwiftUI

struct FaultsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        ScrollView {
            VStack(alignment: .leading, spacing: MayaSpace.s16) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: MayaSpace.s4) {
                        Text("Diagnostic trouble codes")
                            .font(MayaType.title)
                            .foregroundStyle(palette.text)
                        Text("Fault memory is not read in this phase, and freeze-frame values need a vehicle signal pack.")
                            .font(MayaType.body)
                            .foregroundStyle(palette.muted)
                    }
                    Spacer()
                    ValueView(reading: model.activeDtcs, label: "Active faults", scale: .inline, key: .activeDtcs)
                }
                Card {
                    VStack(alignment: .leading, spacing: 0) {
                        SectionHeader("ECU fault memory")
                            .padding(.horizontal, MayaSpace.s12)
                            .padding(.top, MayaSpace.s12)
                        EmptyState(reason: model.activeDtcs.unavailableReason ?? AppModel.signalPackReason)
                    }
                }
                Card {
                    VStack(alignment: .leading, spacing: 0) {
                        SectionHeader("Freeze-frame parameters")
                            .padding(.horizontal, MayaSpace.s12)
                            .padding(.top, MayaSpace.s12)
                        KVRow(label: "Engine speed at capture", reading: model.undecoded(unit: "RPM"), key: .undecoded(unit: "RPM"), showsReason: false)
                        Rectangle().fill(palette.hairline).frame(height: 1)
                        KVRow(label: "Coolant temperature", reading: model.coolantTemp, key: .coolantTemp, showsReason: false)
                        Rectangle().fill(palette.hairline).frame(height: 1)
                        KVRow(label: "High pressure fuel rail", reading: model.undecoded(unit: "bar"), key: .undecoded(unit: "bar"), showsReason: false)
                    }
                    .padding(.bottom, MayaSpace.s8)
                }
            }
            .padding(MayaSpace.s16)
        }
    }
}
