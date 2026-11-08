import MayaKit
import MayaUI
import SwiftUI

/// Faults, Phase 0: every controller Maya expects, with the honest state of its fault
/// memory (not read), and exactly what unlocks reading it. No invented codes.
struct FaultsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        ScrollView {
            VStack(alignment: .leading, spacing: MayaSpace.s20) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: MayaSpace.s4) {
                        Text("Faults")
                            .font(MayaType.title)
                            .foregroundStyle(palette.text)
                        Text("Diagnostic trouble codes live inside each controller's fault memory. Reading them means asking each ECU, so Maya shows none until that is allowed and has been done.")
                            .font(MayaType.body)
                            .foregroundStyle(palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: MayaSpace.s16)
                    ValueView(reading: model.activeDtcs, label: "Active faults", scale: .tile, key: .activeDtcs, showsReason: false)
                        .frame(width: 140)
                }
                unlockPath(palette)
                    .mayaAppear(0)
                controllers(palette)
                    .mayaAppear(1)
                freezeFrame(palette)
                    .mayaAppear(2)
            }
            .padding(.horizontal, MayaSpace.s24)
            .padding(.vertical, MayaSpace.s20)
            .frame(maxWidth: 1180, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    /// The three steps between today and a real fault list, with where each stands.
    private func unlockPath(_ palette: MayaPalette) -> some View {
        Card(role: .hero) {
            VStack(alignment: .leading, spacing: MayaSpace.s16) {
                SectionHeader("How Maya will read faults", systemImage: "road.lanes")
                HStack(alignment: .top, spacing: MayaSpace.s12) {
                    step(1, "Rehearsed in simulation", "The fault read (UDS 0x19 0x02) runs against simulated ECUs in Diagnostics.", done: true, palette)
                    step(2, "Dry run on the car", "Maya shows the exact request against the car's real traffic. Nothing is sent. Gate B.", done: false, palette)
                    step(3, "Read, one ECU at a time", "Owner-armed, predicted first, kill switch live. Gate C.", done: false, palette)
                }
                Button {
                    model.selection = .diagnostics
                } label: {
                    Label("Open Diagnostics", systemImage: "point.3.connected.trianglepath.dotted")
                }
                .buttonStyle(LotusButtonStyle())
            }
            .padding(MayaSpace.s20)
        }
    }

    private func step(_ n: Int, _ title: String, _ detail: String, done: Bool, _ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: MayaSpace.s8) {
            HStack(spacing: MayaSpace.s8) {
                ZStack {
                    Circle()
                        .fill(done ? MayaPalette.ok.opacity(0.18) : palette.raised)
                        .frame(width: 22, height: 22)
                    if done {
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(MayaPalette.ok)
                    } else {
                        Text("\(n)").font(MayaType.caption).foregroundStyle(palette.muted)
                    }
                }
                Text(title).font(MayaType.bodyEmphasis).foregroundStyle(palette.text)
            }
            Text(detail)
                .font(MayaType.caption)
                .foregroundStyle(palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(MayaSpace.s12)
        .background(palette.background.opacity(0.4), in: RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func controllers(_ palette: MayaPalette) -> some View {
        Card {
            VStack(alignment: .leading, spacing: MayaSpace.s12) {
                SectionHeader(
                    "Fault memory by controller",
                    subtitle: model.moduleMap?.authoritative == true
                        ? "Controllers confirmed on the bus"
                        : "Controllers expected from the vehicle profile, not yet confirmed",
                    systemImage: "cpu"
                )
                if let modules = model.moduleMap?.modules, !modules.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(modules.enumerated()), id: \.element.id) { index, module in
                            HStack(spacing: MayaSpace.s12) {
                                Text(module.logicalAddress)
                                    .font(MayaType.code)
                                    .foregroundStyle(palette.muted)
                                    .frame(width: 28, alignment: .leading)
                                Text(module.role)
                                    .font(MayaType.body)
                                    .foregroundStyle(palette.text)
                                Spacer()
                                Text("Not read")
                                    .font(MayaType.caption)
                                    .foregroundStyle(palette.faint)
                                Text(Reading.placeholder)
                                    .font(MayaType.value(13))
                                    .foregroundStyle(palette.faint)
                                    .frame(width: 32, alignment: .trailing)
                            }
                            .padding(.vertical, 9)
                            .accessibilityElement(children: .combine)
                            .accessibilityLabel("\(module.logicalAddress) \(module.role), fault memory not read")
                            if index < modules.count - 1 {
                                Rectangle().fill(palette.hairline).frame(height: 1)
                            }
                        }
                    }
                } else {
                    Text(model.isConnected ? "The profile lists no controllers." : "Not connected")
                        .font(MayaType.body)
                        .foregroundStyle(palette.muted)
                }
            }
            .padding(MayaSpace.s16)
        }
    }

    private func freezeFrame(_ palette: MayaPalette) -> some View {
        Card {
            VStack(alignment: .leading, spacing: MayaSpace.s8) {
                SectionHeader(
                    "Freeze-frame parameters",
                    subtitle: "The conditions an ECU saves when a fault is set. Shown with each fault once faults can be read.",
                    systemImage: "camera.metering.center.weighted"
                )
                VStack(spacing: 0) {
                    KVRow(label: "Engine speed at capture", reading: model.undecoded(unit: "RPM"), key: .undecoded(unit: "RPM"), showsReason: false)
                    Rectangle().fill(palette.hairline).frame(height: 1).padding(.horizontal, MayaSpace.s8)
                    KVRow(label: "Coolant temperature", reading: model.coolantTemp, key: .coolantTemp, showsReason: false)
                    Rectangle().fill(palette.hairline).frame(height: 1).padding(.horizontal, MayaSpace.s8)
                    KVRow(label: "High pressure fuel rail", reading: model.undecoded(unit: "bar"), key: .undecoded(unit: "bar"), showsReason: false)
                }
                .padding(.horizontal, -MayaSpace.s8)
            }
            .padding(MayaSpace.s16)
        }
    }
}
