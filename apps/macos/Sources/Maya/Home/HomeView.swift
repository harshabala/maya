import MayaKit
import MayaUI
import SwiftUI

/// Home (PRD §6.1 without the 3D twin): in five seconds, what is Maya hearing, and what
/// can't it tell yet? The bus instrument is the page's one raised object; everything else is
/// a quiet section. Every number here is a `Reading`.
struct HomeView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MayaSpace.s32) {
                GreetingBand()
                BusActivityHero()
                FindingsSection()
                HStack(alignment: .top, spacing: MayaSpace.s32) {
                    PendingSignals()
                        .frame(maxWidth: .infinity, alignment: .top)
                    RecentActivity()
                        .frame(maxWidth: .infinity, alignment: .top)
                }
            }
            .pageFrame()
        }
    }
}

// MARK: - Greeting

/// Maya speaking: a greeting, one line on what it is hearing, and what you can do about it.
struct GreetingBand: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = MayaPalette(colorScheme)
        // The actions sit beside the greeting, or under it when the inspector narrows the page.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .bottom, spacing: MayaSpace.s32) {
                words(palette)
                    .frame(minWidth: 360, alignment: .leading)
                Spacer(minLength: 0)
                actions
            }
            VStack(alignment: .leading, spacing: MayaSpace.s16) {
                words(palette)
                actions
            }
        }
    }

    private func words(_ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(Greeting.text(hour: Calendar.current.component(.hour, from: Date()), name: model.ownerName))
                .font(MayaType.voice(32))
                .foregroundStyle(palette.text)
            Text(model.statusLine)
                .font(MayaType.voice(16))
                .foregroundStyle(palette.muted)
                .lineSpacing(4)
                .frame(minWidth: 0, idealWidth: 360, maxWidth: 560, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
                .animation(MayaMotion.choose(MayaMotion.fade, reduceMotion: reduceMotion), value: model.statusLine)
        }
        .accessibilityElement(children: .combine)
    }

    private var actions: some View {
        HStack(spacing: MayaSpace.s8) {
            Button {
                model.selection = .liveData
            } label: {
                IconLabel("Open live frames", icon: SidebarItem.liveData.icon)
            }
            .buttonStyle(QuietButtonStyle())
            Button {
                model.paletteQuery = "fixture"
                model.palettePresented = true
            } label: {
                IconLabel("Load replay", icon: .filmStrip)
            }
            .buttonStyle(LotusButtonStyle())
            .disabled(!model.isConnected)
        }
        .fixedSize()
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
                .padding([.horizontal, .top], MayaSpace.s20)
                .padding(.bottom, MayaSpace.s8)
                HStack(alignment: .top, spacing: 0) {
                    readout("RX rate", model.rxRate, .rxRate)
                    readout("Bus load", model.busLoad, .busLoad)
                    readout("Bitrate", model.sessionBitrate, .sessionBitrate)
                    readout("IDs seen", model.idsSeen, .idsSeen)
                }
                .padding(.horizontal, MayaSpace.s8)
                .padding(.bottom, MayaSpace.s12)
                .fixedSize(horizontal: false, vertical: true)
                Rule()
                Group {
                    if lanes.isEmpty {
                        emptyTrace(palette)
                    } else {
                        BusTrace(lanes: lanes, source: model.loadedFixtureName)
                    }
                }
                .padding(MayaSpace.s20)
            }
        }
    }

    private func readout(_ label: String, _ reading: Reading, _ key: ReadingKey) -> some View {
        ValueView(reading: reading, label: label, scale: .tile, key: key)
            .padding(MayaSpace.s12)
            .mayaHover()
            .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func emptyTrace(_ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: MayaSpace.s12) {
            // Flat lanes: the shape of the trace, with nothing on it.
            VStack(spacing: 14) {
                ForEach(0..<4, id: \.self) { _ in
                    Rule()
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
                    .buttonStyle(QuietButtonStyle())
                }
            }
        }
    }
}

// MARK: - Pending signals

/// Signals Maya can name but not read. The shared reason is said once, not on every row.
struct PendingSignals: View {
    private struct Signal: Identifiable {
        var label: String
        var key: ReadingKey
        var id: String { label }
    }

    private static let signals = [
        Signal(label: "Battery voltage", key: .batteryVoltage),
        Signal(label: "Coolant", key: .coolantTemp),
        Signal(label: "Oil temperature", key: .oilTemp),
        Signal(label: "Active trouble codes", key: .activeDtcs),
    ]

    @Environment(AppModel.self) private var model

    var body: some View {
        QuietSection("Waiting for a signal pack", subtitle: "These need a decoder for this car. Until then each shows a dash, never a guess.") {
            RuledRows(Self.signals) { signal in
                KVRow(label: signal.label, reading: model.reading(for: signal.key), key: signal.key, showsReason: false)
            }
        }
    }
}

// MARK: - Activity

struct RecentActivity: View {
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
                // The icon carries the kind; colour only reinforces it.
                Icon(mark.icon, size: 14)
                    .foregroundStyle(palette.tone(mark.tone))
                    .padding(.top, 1)
                if !last {
                    Rectangle().fill(palette.hairlineStrong).frame(width: 1).frame(maxHeight: .infinity)
                        .padding(.top, 2)
                }
            }
            .frame(width: 14)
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

    private var mark: (icon: IconName, tone: MayaTone) {
        switch event.kind {
        case .coreConnected: return (.checkCircle, .ok)
        case .coreUnreachable: return (.warningCircle, .fault)
        case .coreDisconnected: return (.minusCircle, .info)
        case .replayLoaded: return (.filmStrip, .watch)
        case .sessionRecorded: return (.record, .watch)
        }
    }
}
