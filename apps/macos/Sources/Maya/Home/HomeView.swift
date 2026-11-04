import MayaKit
import MayaUI
import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        ScrollView {
            VStack(alignment: .leading, spacing: MayaSpace.s16) {
                VStack(alignment: .leading, spacing: MayaSpace.s4) {
                    Text("System diagnostic overview")
                        .font(MayaType.headline)
                        .foregroundStyle(palette.text)
                    Text("Observer only. Undecoded signals stay unavailable until a vehicle signal pack exists.")
                        .font(MayaType.body)
                        .foregroundStyle(palette.muted)
                }
                HomeMetricGrid()
                HStack(alignment: .top, spacing: MayaSpace.s16) {
                    ControllerTopologyCard().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    VehicleSpecificationCard().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
                RecentEventsCard()
            }
            .padding(MayaSpace.s16)
        }
        .background(palette.background)
    }
}

struct HomeMetricGrid: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Grid(alignment: .topLeading, horizontalSpacing: MayaSpace.s12, verticalSpacing: MayaSpace.s12) {
            GridRow {
                metric("Battery voltage", model.batteryVoltage)
                metric("Coolant", model.coolantTemp)
                metric("Oil temperature", model.oilTemp)
            }
            GridRow {
                metric("CAN RX rate", model.rxRate)
                metric("Active DTCs", model.activeDtcs)
                metric("Bus load", model.busLoad)
            }
        }
    }

    private func metric(_ label: String, _ reading: Reading) -> some View {
        Card {
            ValueView(reading: reading, label: label)
                .padding(MayaSpace.s16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct ControllerTopologyCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: MayaSpace.s8) {
                SectionHeader(
                    "Controller topology",
                    subtitle: model.platformReading.isAvailable ? model.platformReading.displayText : nil
                )
                .padding(.horizontal, MayaSpace.s12)
                .padding(.top, MayaSpace.s12)
                ModuleMapList(map: model.moduleMap, connected: model.isConnected)
                    .padding(.bottom, MayaSpace.s8)
            }
        }
    }
}

struct VehicleSpecificationCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        Card {
            VStack(alignment: .leading, spacing: MayaSpace.s4) {
                SectionHeader("Hardware specification")
                    .padding(.horizontal, MayaSpace.s12)
                    .padding(.top, MayaSpace.s12)
                KVRow(label: "Platform", reading: model.platformReading)
                Rectangle().fill(palette.hairline).frame(height: 1)
                KVRow(label: "Engine", reading: model.engineReading)
                Rectangle().fill(palette.hairline).frame(height: 1)
                KVRow(label: "Transmission", reading: model.transmissionReading)
                Rectangle().fill(palette.hairline).frame(height: 1)
                KVRow(label: "Profile kind", reading: model.profileKindReading)
                Rectangle().fill(palette.hairline).frame(height: 1)
                KVRow(label: "Bus bitrate", reading: model.sessionBitrate)
                Rectangle().fill(palette.hairline).frame(height: 1)
                KVRow(label: "Diagnostic protocol", value: "Passive CAN observation")
                Rectangle().fill(palette.hairline).frame(height: 1)
                KVRow(label: "Safety interlock", value: "Compile-Time TX Interlock")
            }
            .padding(.bottom, MayaSpace.s8)
        }
    }
}

struct RecentEventsCard: View {
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: MayaSpace.s4) {
                SectionHeader("Recent diagnostic events")
                    .padding(.horizontal, MayaSpace.s12)
                    .padding(.top, MayaSpace.s12)
                EmptyState(reason: "No diagnostic events recorded.")
            }
        }
    }
}
