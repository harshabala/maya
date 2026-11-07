import MayaKit
import MayaUI
import SwiftUI

/// Home, Phase 0 (PRD §6.1 without the 3D twin): in five seconds, what is Maya hearing,
/// and what can't it tell yet? Every number on this page is a `Reading`.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MayaSpace.s20) {
                GreetingBand()
                    .mayaAppear(0)
                BusActivityHero()
                    .mayaAppear(1)
                HStack(alignment: .top, spacing: MayaSpace.s16) {
                    PendingSignalsCard()
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    VehicleCard()
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
                .fixedSize(horizontal: false, vertical: true)
                .mayaAppear(2)
                HStack(alignment: .top, spacing: MayaSpace.s16) {
                    ControllerTopologyCard()
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    RecentActivityCard()
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
                .fixedSize(horizontal: false, vertical: true)
                .mayaAppear(3)
            }
            .padding(.horizontal, MayaSpace.s24)
            .padding(.top, MayaSpace.s24)
            .padding(.bottom, MayaSpace.s24)
            .frame(maxWidth: 1180, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - Greeting

struct GreetingBand: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        HStack(alignment: .top, spacing: MayaSpace.s16) {
            LotusGlyph(size: 30, mood: model.coreOffline ? .absent : .present, drawsIn: true)
                .padding(.top, 6)
            VStack(alignment: .leading, spacing: 6) {
                Text(Greeting.text(hour: Calendar.current.component(.hour, from: Date())))
                    .font(MayaType.display)
                    .foregroundStyle(palette.text)
                Text(model.statusLine)
                    .font(.system(size: 14))
                    .foregroundStyle(palette.muted)
                    .lineSpacing(2)
                    .frame(maxWidth: 640, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
                    .animation(MayaMotion.fade, value: model.statusLine)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Bus activity

struct BusActivityHero: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let lanes = model.busLanes
        Card(role: .hero) {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(
                    "Bus activity",
                    subtitle: "Every received frame, by identifier. Counted, not decoded.",
                    systemImage: "waveform.path"
                ) {
                    let total = BusActivity.distinctIds(model.frames)
                    if total > lanes.count {
                        Text("Busiest \(lanes.count) of \(total)")
                            .font(MayaType.caption)
                            .foregroundStyle(palette.faint)
                    }
                }
                .padding(MayaSpace.s20)
                if lanes.isEmpty {
                    emptyTrace(palette)
                } else {
                    BusTrace(lanes: lanes)
                        .padding(.horizontal, MayaSpace.s20)
                        .padding(.bottom, MayaSpace.s20)
                }
                Rectangle().fill(palette.hairline).frame(height: 1)
                HStack(alignment: .top, spacing: 0) {
                    readout("RX rate", model.rxRate, .rxRate)
                    divider(palette)
                    readout("Bus load", model.busLoad, .busLoad)
                    divider(palette)
                    readout("Bitrate", model.sessionBitrate, .sessionBitrate)
                    divider(palette)
                    readout("IDs seen", model.idsSeen, .idsSeen)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func readout(_ label: String, _ reading: Reading, _ key: ReadingKey) -> some View {
        ValueView(reading: reading, label: label, scale: .tile, key: key)
            .padding(MayaSpace.s20)
            .mayaHover(radius: 0)
            .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func divider(_ palette: MayaPalette) -> some View {
        Rectangle().fill(palette.hairline).frame(width: 1)
    }

    private func emptyTrace(_ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: MayaSpace.s12) {
            // Flat lanes: the shape of the trace, with nothing on it.
            VStack(spacing: 14) {
                ForEach(0..<4, id: \.self) { _ in
                    Rectangle().fill(palette.hairline).frame(height: 1)
                }
            }
            .padding(.vertical, MayaSpace.s8)
            HStack(spacing: MayaSpace.s12) {
                Text("Nothing on the bus yet. Load a recording and Maya will listen to it.")
                    .font(MayaType.body)
                    .foregroundStyle(palette.muted)
                Spacer()
                if model.isConnected {
                    Button("Load replay…") {
                        model.paletteQuery = "fixture"
                        model.palettePresented = true
                    }
                    .buttonStyle(LotusButtonStyle())
                }
            }
        }
        .padding(.horizontal, MayaSpace.s20)
        .padding(.bottom, MayaSpace.s20)
    }
}

// MARK: - Pending signals

/// Signals Maya can name but not read. The shared reason is said once, not on every row.
struct PendingSignalsCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        Card {
            VStack(alignment: .leading, spacing: MayaSpace.s8) {
                SectionHeader(
                    "Waiting for a signal pack",
                    subtitle: "Needs a decoder for this car. A dash until then, never a guess.",
                    systemImage: "square.stack.3d.up"
                )
                .padding(.horizontal, MayaSpace.s16)
                .padding(.top, MayaSpace.s16)
                .padding(.bottom, MayaSpace.s4)
                VStack(spacing: 0) {
                    row("Battery voltage", model.batteryVoltage, .batteryVoltage, palette)
                    row("Coolant", model.coolantTemp, .coolantTemp, palette)
                    row("Oil temperature", model.oilTemp, .oilTemp, palette)
                    row("Active trouble codes", model.activeDtcs, .activeDtcs, palette, last: true)
                }
                .padding(.horizontal, MayaSpace.s8)
                .padding(.bottom, MayaSpace.s8)
            }
        }
    }

    private func row(_ label: String, _ reading: Reading, _ key: ReadingKey, _ palette: MayaPalette, last: Bool = false) -> some View {
        VStack(spacing: 0) {
            KVRow(label: label, reading: reading, key: key, showsReason: false)
            if !last {
                Rectangle().fill(palette.hairline).frame(height: 1).padding(.horizontal, MayaSpace.s8)
            }
        }
    }
}

// MARK: - Vehicle

struct VehicleCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        Card {
            VStack(alignment: .leading, spacing: MayaSpace.s8) {
                SectionHeader("Vehicle", subtitle: "From the vehicle profile", systemImage: "car.side")
                    .padding(.horizontal, MayaSpace.s16)
                    .padding(.top, MayaSpace.s16)
                    .padding(.bottom, MayaSpace.s4)
                VStack(spacing: 0) {
                    KVRow(label: "Name", reading: model.nicknameReading, key: .profile(.nickname))
                    hairline(palette)
                    KVRow(label: "Model", reading: modelLine, key: .profile(.model))
                    hairline(palette)
                    KVRow(label: "Engine", reading: model.engineReading, key: .profile(.engine))
                    hairline(palette)
                    KVRow(label: "Transmission", reading: model.transmissionReading, key: .profile(.transmission))
                    hairline(palette)
                    KVRow(label: "Platform", reading: model.platformReading, key: .profile(.platform))
                }
                .padding(.horizontal, MayaSpace.s8)
                .padding(.bottom, MayaSpace.s8)
            }
        }
    }

    /// "2018 Skoda Octavia" when the profile has them; the model reading otherwise.
    private var modelLine: Reading {
        let parts = [model.modelYearReading, model.makeReading, model.modelReading].filter(\.isAvailable)
        guard parts.count > 1 else { return model.modelReading }
        return Reading(
            text: parts.map(\.displayText).joined(separator: " "),
            provenance: .reference,
            source: ReadingSource(definition: "vehicle.get_profile"),
            state: .inactive
        )
    }

    private func hairline(_ palette: MayaPalette) -> some View {
        Rectangle().fill(palette.hairline).frame(height: 1).padding(.horizontal, MayaSpace.s8)
    }
}

// MARK: - Controllers and activity

struct ControllerTopologyCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        Card {
            VStack(alignment: .leading, spacing: MayaSpace.s12) {
                SectionHeader(
                    "Controllers",
                    subtitle: model.moduleMap?.authoritative == true ? "Confirmed on the bus" : "Expected from the profile, not yet confirmed",
                    systemImage: "cpu"
                )
                if let modules = model.moduleMap?.modules, !modules.isEmpty {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: MayaSpace.s8)], spacing: MayaSpace.s8) {
                        ForEach(modules) { module in
                            HStack(spacing: MayaSpace.s8) {
                                Text(module.logicalAddress)
                                    .font(MayaType.code)
                                    .foregroundStyle(palette.muted)
                                    .frame(width: 22, alignment: .leading)
                                Text(module.role)
                                    .font(MayaType.body)
                                    .foregroundStyle(palette.text)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                                Circle()
                                    .strokeBorder(palette.faint, lineWidth: 1)
                                    .frame(width: 6, height: 6)
                                    .help("Not yet confirmed on the bus")
                            }
                            .padding(.horizontal, MayaSpace.s8)
                            .padding(.vertical, 7)
                            .background(palette.raised.opacity(colorScheme == .dark ? 0.5 : 0.7), in: RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous))
                            .accessibilityElement(children: .combine)
                            .accessibilityLabel("\(module.logicalAddress) \(module.role), not yet confirmed")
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
}

struct RecentActivityCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        Card {
            VStack(alignment: .leading, spacing: MayaSpace.s12) {
                SectionHeader("Recent activity", systemImage: "clock")
                if let name = model.loadedFixtureName {
                    HStack(alignment: .top, spacing: MayaSpace.s12) {
                        Circle()
                            .fill(MayaPalette.watch)
                            .frame(width: 7, height: 7)
                            .padding(.top, 5)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Replay loaded")
                                .font(MayaType.bodyEmphasis)
                                .foregroundStyle(palette.text)
                            Text(name)
                                .font(MayaType.code)
                                .foregroundStyle(palette.muted)
                        }
                    }
                }
                Text("Connections, scans and faults will collect here as they happen.")
                    .font(MayaType.body)
                    .foregroundStyle(palette.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(MayaSpace.s16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
