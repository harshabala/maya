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
            VStack(alignment: .leading, spacing: MayaSpace.s32) {
                GreetingBand()
                // The car and what you can do with it come before the evidence about it.
                VehicleSection()
                FindingsSection()
                BusActivityHero()
                HStack(alignment: .top, spacing: MayaSpace.s32) {
                    PendingSignalsCard()
                        .frame(maxWidth: .infinity, alignment: .top)
                    RecentActivityCard()
                        .frame(maxWidth: .infinity, alignment: .top)
                }
                ControllerTopologyCard()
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = MayaPalette(colorScheme)
        HStack(alignment: .top, spacing: MayaSpace.s16) {
            LotusGlyph(size: 30, mood: model.coreOffline ? .absent : .present, drawsIn: true, moment: "lotus.greeting")
                .padding(.top, 6)
            VStack(alignment: .leading, spacing: 6) {
                // The greeting and status line are Maya speaking, so they use its voice.
                Text(Greeting.text(hour: Calendar.current.component(.hour, from: Date()), name: model.ownerName))
                    .font(MayaType.voice(32))
                    .foregroundStyle(palette.text)
                Text(model.statusLine)
                    .font(MayaType.voice(16))
                    .foregroundStyle(palette.muted)
                    .lineSpacing(4)
                    .frame(maxWidth: 640, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
                    .animation(MayaMotion.choose(MayaMotion.fade, reduceMotion: reduceMotion), value: model.statusLine)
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
                    subtitle: "Every received frame, by identifier. Counted, not decoded."
                ) {
                    let total = model.distinctIdsCount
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
                    BusTrace(lanes: lanes, source: model.loadedFixtureName)
                        .padding(.horizontal, MayaSpace.s20)
                        .padding(.bottom, MayaSpace.s20)
                }
                Rectangle().fill(palette.hairline).frame(height: 1)
                HStack(alignment: .top, spacing: 0) {
                    readout("RX rate", model.rxRate, .rxRate)
                    readout("Bus load", model.busLoad, .busLoad)
                    readout("Bitrate", model.sessionBitrate, .sessionBitrate)
                    readout("IDs seen", model.idsSeen, .idsSeen)
                }
                .padding(.horizontal, MayaSpace.s4)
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
        QuietSection("Waiting for a signal pack", subtitle: "These need a decoder for this car. Each shows a dash until then, never a guess.") {
            VStack(spacing: 0) {
                row("Battery voltage", model.batteryVoltage, .batteryVoltage, palette)
                row("Coolant", model.coolantTemp, .coolantTemp, palette)
                row("Oil temperature", model.oilTemp, .oilTemp, palette)
                row("Active trouble codes", model.activeDtcs, .activeDtcs, palette, last: true)
            }
            .padding(.horizontal, -MayaSpace.s12)
        }
    }

    private func row(_ label: String, _ reading: Reading, _ key: ReadingKey, _ palette: MayaPalette, last: Bool = false) -> some View {
        VStack(spacing: 0) {
            KVRow(label: label, reading: reading, key: key, showsReason: false)
            if !last {
                Rectangle().fill(palette.hairline).frame(height: 1).padding(.horizontal, MayaSpace.s12)
            }
        }
    }
}

// MARK: - Vehicle

/// Until the 3D twin exists: the car's name, what Maya knows about it, how it is
/// connected, and what you can do from here. No stock photography.
struct VehicleSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        // The car's identity leads; the page actions sit beside it when the canvas is
        // wide enough and drop beneath it when it isn't. No section label: the name is one.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: MayaSpace.s24) {
                identity(palette).fixedSize()
                Spacer(minLength: 0)
                QuickActions()
            }
            VStack(alignment: .leading, spacing: MayaSpace.s16) {
                identity(palette)
                QuickActions()
            }
        }
    }

    private func identity(_ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: MayaSpace.s8) {
            HStack(alignment: .firstTextBaseline, spacing: MayaSpace.s12) {
                Button {
                    model.inspect(.profile(.nickname), label: "Vehicle")
                } label: {
                    Text(model.nicknameReading.isAvailable ? model.nicknameReading.displayText : "No vehicle profile")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(model.nicknameReading.isAvailable ? palette.text : palette.muted)
                }
                .buttonStyle(.plain)
                if let line = identityLine {
                    Text(line)
                        .font(MayaType.body)
                        .foregroundStyle(palette.muted)
                }
            }
            // The source is already in the toolbar and status bar; say only what isn't.
            Text("Recording from the car needs the adapter.")
                .font(MayaType.caption)
                .foregroundStyle(palette.faint)
        }
    }

    /// "2018 Skoda Octavia, 1.8 TSI, 7-speed DSG / DQ200 family" from whatever the profile has.
    private var identityLine: String? {
        let car = [model.modelYearReading, model.makeReading, model.modelReading]
            .filter(\.isAvailable).map(\.displayText).joined(separator: " ")
        let parts = ([car] + [model.engineReading, model.transmissionReading].filter(\.isAvailable).map(\.displayText))
            .filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}

/// Load replay, Start recording (honestly disabled), and the developer monitor.
struct QuickActions: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: MayaSpace.s8) {
            Button {
                model.paletteQuery = "fixture"
                model.palettePresented = true
            } label: {
                Label("Load replay", systemImage: "play.circle")
            }
            .buttonStyle(LotusButtonStyle())
            .disabled(!model.isConnected)
            Button {
                model.selection = .liveData
            } label: {
                Label("Open CAN monitor", systemImage: "waveform.path.ecg")
            }
            .buttonStyle(QuietButtonStyle())
            Button {} label: {
                Label("Start recording", systemImage: "record.circle")
            }
            .buttonStyle(QuietButtonStyle())
            .disabled(true)
            .help("Recording from the car needs the adapter. This phase reads recordings only.")
        }
        .fixedSize()
    }
}

// MARK: - Controllers and activity

struct ControllerTopologyCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let confirmed = model.moduleMap?.authoritative == true
        QuietSection(
            "Controllers",
            subtitle: model.moduleMap?.authoritative == true ? "Confirmed on the bus" : "Expected from the profile, not yet confirmed"
        ) {
                if let modules = model.moduleMap?.modules, !modules.isEmpty {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: MayaSpace.s8)], spacing: MayaSpace.s8) {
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
                            }
                            .help("\(module.role), \(confirmed ? "confirmed on the bus" : "not yet confirmed on the bus")")
                            .padding(.horizontal, MayaSpace.s8)
                            .padding(.vertical, 7)
                            .background(palette.raised.opacity(colorScheme == .dark ? 0.5 : 0.7), in: RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous))
                            .accessibilityElement(children: .combine)
                            .accessibilityLabel("\(module.logicalAddress) \(module.role), \(confirmed ? "confirmed" : "not yet confirmed")")
                        }
                    }
                } else {
                    Text(model.isConnected ? "The profile lists no controllers." : "Not connected")
                        .font(MayaType.body)
                        .foregroundStyle(palette.muted)
                }
        }
    }
}

struct RecentActivityCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = MayaPalette(colorScheme)
        QuietSection("Recent activity", subtitle: "Events from this session") {
                if model.activity.isEmpty {
                    Text("Connections, recordings and faults will collect here as they happen.")
                        .font(MayaType.body)
                        .foregroundStyle(palette.faint)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(model.activity.prefix(5).enumerated()), id: \.element.id) { index, event in
                            ActivityRow(event: event, last: index == min(model.activity.count, 5) - 1)
                                .transition(MayaMotion.rise(reduceMotion, by: 4))
                        }
                    }
                    // Size to the rows, so the spine doesn't stretch to the column beside it.
                    .fixedSize(horizontal: false, vertical: true)
                    // A new event slides in at the top and the rest reflow, instead of jumping.
                    .animation(MayaMotion.choose(MayaMotion.screen, reduceMotion: reduceMotion), value: model.activity.first?.id)
                }
        }
    }
}

/// A timeline row: a dot on a hairline spine, the event, its detail and its time.
struct ActivityRow: View {
    var event: ActivityEvent
    var last: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        HStack(alignment: .top, spacing: MayaSpace.s12) {
            VStack(spacing: 0) {
                // The symbol carries the kind; colour only reinforces it.
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(color)
                    .frame(width: 13, height: 13)
                    .padding(.top, 2)
                    .accessibilityHidden(true)
                if !last {
                    Rectangle().fill(palette.hairlineStrong).frame(width: 1).frame(maxHeight: .infinity)
                        .padding(.top, 2)
                }
            }
            .frame(width: 13)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(event.kind.title)
                        .font(MayaType.bodyEmphasis)
                        .foregroundStyle(palette.text)
                    Spacer()
                    Text(event.date, style: .time)
                        .font(MayaType.caption)
                        .monospacedDigit()
                        .foregroundStyle(palette.faint)
                }
                if let detail = event.detail {
                    Text(detail)
                        .font(MayaType.caption)
                        .foregroundStyle(palette.muted)
                        .lineLimit(2)
                }
            }
            .padding(.bottom, last ? 0 : MayaSpace.s12)
        }
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch event.kind {
        case .coreConnected: return "checkmark.circle.fill"
        case .coreUnreachable: return "exclamationmark.circle.fill"
        case .coreDisconnected: return "minus.circle.fill"
        case .replayLoaded: return "play.circle.fill"
        case .sessionRecorded: return "record.circle.fill"
        }
    }

    private var color: Color {
        switch event.kind {
        case .coreConnected: return MayaPalette.ok
        case .coreUnreachable: return MayaPalette.fault
        case .coreDisconnected: return MayaPalette.info
        case .replayLoaded, .sessionRecorded: return MayaPalette.watch
        }
    }
}
