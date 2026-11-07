import MayaKit
import MayaUI
import SwiftUI

struct HealthView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        ScrollView {
            VStack(alignment: .leading, spacing: MayaSpace.s16) {
                VStack(alignment: .leading, spacing: MayaSpace.s4) {
                    Text("Subsystem health")
                        .font(MayaType.title)
                        .foregroundStyle(palette.text)
                    Text("These signals are not decoded yet. Each one stays unavailable until a vehicle signal pack exists.")
                        .font(MayaType.body)
                        .foregroundStyle(palette.muted)
                }
                healthGroup("Battery and electrical", rows: [
                    ("Terminal 30 voltage", model.batteryVoltage, .batteryVoltage),
                    ("Battery state of health", model.undecoded(unit: "%"), .undecoded(unit: "%")),
                    ("Resting voltage, key off", model.undecoded(unit: "V"), .undecoded(unit: "V")),
                    ("Internal resistance", model.undecoded(unit: "mΩ"), .undecoded(unit: "mΩ")),
                ])
                healthGroup("Thermal regulation", rows: [
                    ("Engine coolant temperature", model.coolantTemp, .coolantTemp),
                    ("Engine oil temperature", model.oilTemp, .oilTemp),
                    ("Intake air temperature", model.undecoded(unit: "°C"), .undecoded(unit: "°C")),
                    ("Radiator fan duty cycle", model.undecoded(unit: "%"), .undecoded(unit: "%")),
                ])
                healthGroup("Transmission clutch status", rows: [
                    ("Clutch K1 slip speed", model.undecoded(unit: "RPM"), .undecoded(unit: "RPM")),
                    ("Clutch K2 slip speed", model.undecoded(unit: "RPM"), .undecoded(unit: "RPM")),
                    ("Mechatronics hydraulic pressure", model.undecoded(unit: "bar"), .undecoded(unit: "bar")),
                    ("Transmission fluid temperature", model.undecoded(unit: "°C"), .undecoded(unit: "°C")),
                ])
            }
            .padding(MayaSpace.s16)
        }
    }

    private func healthGroup(_ title: String, rows: [(String, Reading, ReadingKey)]) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(title)
                    .padding(.horizontal, MayaSpace.s12)
                    .padding(.top, MayaSpace.s12)
                    .padding(.bottom, MayaSpace.s8)
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    KVRow(label: row.0, reading: row.1, key: row.2, showsReason: false)
                    if index < rows.count - 1 {
                        Rectangle().fill(MayaPalette(colorScheme).hairline).frame(height: 1)
                    }
                }
            }
            .padding(.bottom, MayaSpace.s8)
        }
    }
}
