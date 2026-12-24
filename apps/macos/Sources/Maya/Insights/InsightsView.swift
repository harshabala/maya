import AppKit
import MayaKit
import MayaUI
import SwiftUI

/// Every sensor Maya watches, what it makes of each one, and how it got there. Until there
/// are decoded trips from the car the only trips are synthetic, and the page says so.
struct InsightsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let sensors = model.sensors
        Page(
            item: .insights,
            subtitle: "What Maya makes of each sensor, and how it got there.",
            accessory: {
                if model.demoFindingsEnabled {
                    StatusCapsule(FindingsPresentation.demoMarker, tone: .info)
                        .help(model.insightReport?.sourceLabel ?? "")
                    Button("Hide demo data") { Task { await model.setDemoFindings(false) } }
                        .buttonStyle(QuietButtonStyle())
                }
            }
        ) {
            if let error = model.insightError {
                Text("Demo trips could not be loaded: \(error)")
                    .font(MayaType.body)
                    .foregroundStyle(palette.fault)
            } else if sensors.isEmpty {
                Card {
                    EmptyState(
                        reason: "I have no trips from the car yet. You can see how I think on synthetic trips until then.",
                        actionTitle: model.isConnected ? "Show demo data" : nil,
                        action: { Task { await model.setDemoFindings(true) } }
                    )
                }
            } else {
                let open = sensors.first { $0.id == model.insightSensor } ?? sensors[0]
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: MayaSpace.s24) {
                        SensorList(sensors: sensors, open: open)
                            .frame(width: 224)
                        SensorDetail(sensor: open)
                            .id(open.id)
                            .frame(minWidth: 480, idealWidth: 480, maxWidth: .infinity)
                    }
                    VStack(alignment: .leading, spacing: MayaSpace.s24) {
                        SensorChips(sensors: sensors, open: open)
                        SensorDetail(sensor: open).id(open.id)
                    }
                }
            }
        }
    }
}

extension SensorVerdict {
    var tone: MayaTone {
        switch self {
        case .steady: return .ok
        case .learning: return .info
        case .watch: return .info
        case .confirmed: return .watch
        }
    }
}

// MARK: - The sensors

private struct SensorList: View {
    let sensors: [Sensor]
    let open: Sensor
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(spacing: MayaSpace.s2) {
            ForEach(sensors) { sensor in
                let aside = model.setAsideReason(sensor) != nil
                Button { model.openInsight(sensor.id) } label: {
                    HStack(spacing: MayaSpace.s12) {
                        Icon(aside ? .eyeSlash : sensor.latest.icon, size: MayaIconSize.regular)
                            .foregroundStyle(aside ? palette.faint : palette.tone(sensor.latest.tone))
                        VStack(alignment: .leading, spacing: MayaSpace.s2) {
                            Text(sensor.name)
                                .font(MayaType.body)
                                .foregroundStyle(palette.text)
                                .lineLimit(1)
                            Text(aside ? "Set aside" : sensor.latest.label)
                                .font(MayaType.caption)
                                .foregroundStyle(palette.muted)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, MayaSpace.s12)
                    .padding(.vertical, MayaSpace.s8)
                    .mayaSelectionChrome(isSelected: sensor.id == open.id)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityAddTraits(sensor.id == open.id ? .isSelected : [])
            }
        }
    }
}

/// The same choice in a row, for when the inspector leaves no room beside the card.
private struct SensorChips: View {
    let sensors: [Sensor]
    let open: Sensor
    @Environment(AppModel.self) private var model

    var body: some View {
        FlowRow(spacing: MayaSpace.s8) {
            ForEach(sensors) { sensor in
                ChoiceChip(
                    sensor.name,
                    icon: model.setAsideReason(sensor) == nil ? sensor.latest.icon : .eyeSlash,
                    selected: sensor.id == open.id
                ) { model.openInsight(sensor.id) }
            }
        }
    }
}

// MARK: - One sensor

private struct SensorDetail: View {
    let sensor: Sensor
    @Environment(AppModel.self) private var model
    @State private var condition: String?
    @State private var replay: Task<Void, Never>?
    @State private var copied = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var trace: SensorTrace { sensor.traces.first { $0.id == condition } ?? sensor.traces[0] }
    private var trip: Int { min(model.insightTrip ?? trace.lastTrip, trace.lastTrip) }

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let thinking = SensorThinking(
            sensor: sensor, trace: trace, trip: trip,
            confirmTrips: model.insightReport?.confirmTrips ?? 0
        )
        VStack(alignment: .leading, spacing: MayaSpace.s24) {
            Card(role: .hero) {
                VStack(alignment: .leading, spacing: MayaSpace.s20) {
                    verdict(thinking, palette)
                    if sensor.traces.count > 1 { conditions }
                    DriftChart(trace: trace, trip: Binding(get: { trip }, set: { stop(); show($0) }))
                    controls(palette)
                }
                .padding(MayaSpace.s24)
            }
            if sensor.latest >= .watch { actions(palette) }
            QuietSection(trip == trace.lastTrip ? "How I got here" : "What I knew after trip \(trip)") {
                Steps(steps: thinking.steps)
                    .animation(MayaMotion.choose(MayaMotion.screen, reduceMotion: reduceMotion), value: thinking.steps.map(\.id))
            }
        }
        .onDisappear { stop() }
    }

    private func verdict(_ thinking: SensorThinking, _ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: MayaSpace.s8) {
            HStack(spacing: MayaSpace.s12) {
                Text(sensor.name)
                    .font(MayaType.headline)
                    .foregroundStyle(palette.muted)
                Spacer(minLength: 0)
                StatusCapsule(thinking.verdict.label, tone: thinking.verdict.tone)
            }
            // Room for a second line is always kept, so the chart holds still while trips replay.
            VStack(alignment: .leading, spacing: MayaSpace.s8) {
                Text(thinking.conclusion)
                    .font(MayaType.voice(20))
                    .foregroundStyle(palette.text)
                Text(thinking.nextStep)
                    .font(MayaType.body)
                    .foregroundStyle(palette.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: 76, alignment: .top)
        }
    }

    private var conditions: some View {
        FlowRow(spacing: MayaSpace.s8) {
            ForEach(sensor.traces) { item in
                ChoiceChip(
                    item.regime.prefix(1).uppercased() + item.regime.dropFirst(),
                    icon: item.verdict(asOf: min(trip, item.lastTrip)).icon,
                    selected: item.id == trace.id
                ) { condition = item.id }
            }
        }
    }

    private func controls(_ palette: MayaPalette) -> some View {
        HStack(spacing: MayaSpace.s12) {
            Button { replay == nil ? play() : stop() } label: {
                HStack(spacing: 6) {
                    Icon(replay == nil ? .play : .pause, size: MayaIconSize.small)
                    Text(replay == nil ? "Replay my thinking" : "Pause")
                }
            }
            .buttonStyle(QuietButtonStyle())
            if trip != trace.lastTrip, replay == nil {
                Button("Back to now") { show(trace.lastTrip) }
                    .buttonStyle(QuietButtonStyle())
            }
            Spacer(minLength: 0)
            Text("After trip \(trip) of \(trace.lastTrip)")
                .font(MayaType.caption)
                .monospacedDigit()
                .foregroundStyle(palette.faint)
        }
    }

    private func actions(_ palette: MayaPalette) -> some View {
        QuietSection("What you can do") {
            HStack(spacing: MayaSpace.s12) {
                // A change that is still being checked is not worth anyone's time yet.
                if sensor.latest == .confirmed {
                    Button { copyNote() } label: {
                        HStack(spacing: 6) {
                            Icon(copied ? .checkCircle : .copy, size: MayaIconSize.small)
                            Text(copied ? "Copied" : "Copy a note for the workshop")
                        }
                    }
                    .buttonStyle(LotusButtonStyle())
                }
                if let reason = model.setAsideReason(sensor) {
                    Text("Set aside: \(reason.rawValue).")
                        .font(MayaType.body)
                        .foregroundStyle(palette.muted)
                    Button("Undo") { model.setAside(sensor, nil) }
                        .buttonStyle(QuietButtonStyle())
                } else {
                    Menu("Set aside") {
                        ForEach(SetAsideReason.allCases, id: \.self) { reason in
                            Button(reason.rawValue) { model.setAside(sensor, reason) }
                        }
                    }
                    .menuStyle(.button)
                    .menuIndicator(.hidden)
                    .buttonStyle(QuietButtonStyle())
                    .fixedSize()
                    .help("Hides it from Home. It comes back if I become surer of it.")
                }
                if let place = CarSensor.behind(sensor.id).first {
                    Button { model.showOnCar(place.code) } label: {
                        HStack(spacing: 6) {
                            Icon(.cube, size: MayaIconSize.small)
                            Text("Show it on the car")
                        }
                    }
                    .buttonStyle(QuietButtonStyle())
                }
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: Acting

    private func show(_ trip: Int) {
        model.insightTrip = trip >= trace.lastTrip ? nil : trip
    }

    private func play() {
        let (first, last) = (trace.points.first?.trip ?? 0, trace.lastTrip)
        let start = trip == last ? first : trip
        // The whole history in about nine seconds, however long it is.
        let pace = min(110, max(9_000 / max(last - start, 1), 16))
        replay = Task {
            for next in start...last {
                show(next)
                // Slower where something happens, so a turning point can be read.
                let turning = trace.events.contains { $0.trip == next && $0.kind != .onset }
                try? await Task.sleep(for: .milliseconds(turning ? 1400 : pace))
                if Task.isCancelled { return }
            }
            replay = nil
        }
    }

    private func stop() {
        replay?.cancel()
        replay = nil
    }

    private func copyNote() {
        let thinking = SensorThinking(
            sensor: sensor, trace: trace, trip: trace.lastTrip,
            confirmTrips: model.insightReport?.confirmTrips ?? 0
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(
            thinking.workshopNote(sourceLabel: model.insightReport?.sourceLabel ?? ""), forType: .string
        )
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }
}

// MARK: - The steps

/// The steps on a rail, each with what it rests on beneath it.
private struct Steps: View {
    let steps: [ThoughtStep]
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(steps) { step in
                HStack(alignment: .top, spacing: MayaSpace.s12) {
                    VStack(spacing: MayaSpace.s4) {
                        Icon(step.icon, size: MayaIconSize.regular)
                            .foregroundStyle(step.kind == .confirmed ? palette.watch : palette.muted)
                            .frame(width: 20, height: 20)
                        if step.id != steps.last?.id { Rule(.vertical).frame(maxHeight: .infinity) }
                    }
                    VStack(alignment: .leading, spacing: MayaSpace.s4) {
                        Text(step.says)
                            .font(MayaType.body)
                            .foregroundStyle(palette.text)
                        Text(step.because)
                            .font(MayaType.caption)
                            .foregroundStyle(palette.muted)
                    }
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, MayaSpace.s2)
                    .padding(.bottom, MayaSpace.s16)
                    .frame(maxWidth: 560, alignment: .leading)
                }
                .fixedSize(horizontal: false, vertical: true)
                // Moves as one piece, so words never slide past their own icon.
                .geometryGroup()
                .accessibilityElement(children: .combine)
                .transition(MayaMotion.rise(reduceMotion))
            }
        }
    }
}
