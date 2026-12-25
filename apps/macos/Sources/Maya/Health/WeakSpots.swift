import MayaKit
import MayaUI
import SwiftUI

/// The ways this car is known to fail slowly, each with what Maya sees of its first sign and
/// how well that sign did in the drills. One is open at a time.
struct WeakSpots: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = MayaPalette(colorScheme)
        QuietSection("Known weak spots", subtitle: "Slow failures this kind of engine and gearbox is known for. I watch for the first sign of each.") {
            if let error = model.failureError {
                Text("The weak spots could not be loaded: \(error)")
                    .font(MayaType.body)
                    .foregroundStyle(palette.fault)
            } else if let report = model.failureReport {
                VStack(alignment: .leading, spacing: MayaSpace.s2) {
                    ForEach(WeakSpot.allCases) { spot in
                        let story = WeakSpotStory(spot: spot, report: report)
                        row(story, palette).id(spot)
                        if model.weakSpot == spot {
                            WeakSpotDetail(story: story)
                                .padding(.leading, 44)
                                .padding(.trailing, MayaSpace.s12)
                                .padding(.top, MayaSpace.s8)
                                .padding(.bottom, MayaSpace.s24)
                                .transition(MayaMotion.rise(reduceMotion))
                        }
                    }
                }
                .animation(MayaMotion.choose(MayaMotion.screen, reduceMotion: reduceMotion), value: model.weakSpot)
                Text("In the drills, \(report.drills.healthy.alarmed) of \(report.drills.healthy.cars) healthy simulated cars got a false alarm in a year. A real car will differ. Sudden failures, like a snapped wire, give no early sign.")
                    .font(MayaType.caption)
                    .foregroundStyle(palette.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func row(_ story: WeakSpotStory, _ palette: MayaPalette) -> some View {
        let state = story.report.state(story.spot)
        let open = model.weakSpot == story.spot
        return Button { model.weakSpot = open ? nil : story.spot } label: {
            HStack(spacing: MayaSpace.s12) {
                Icon(story.spot.icon, size: MayaIconSize.regular)
                    .foregroundStyle(palette.muted)
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: MayaSpace.s2) {
                    Text(story.spot.name)
                        .font(MayaType.body)
                        .foregroundStyle(palette.text)
                    Text(story.spot.firstSign)
                        .font(MayaType.caption)
                        .foregroundStyle(palette.muted)
                }
                Spacer(minLength: MayaSpace.s12)
                if let state, state >= .watch {
                    StatusCapsule(story.label, tone: state.tone)
                } else {
                    Text(story.label)
                        .font(MayaType.caption)
                        .foregroundStyle(palette.muted)
                }
                Icon(.caretRight, size: MayaIconSize.small)
                    .foregroundStyle(palette.faint)
                    .rotationEffect(.degrees(open ? 90 : 0))
            }
            .padding(.horizontal, MayaSpace.s12)
            .padding(.vertical, MayaSpace.s8)
            .mayaSelectionChrome(isSelected: open)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityValue(open ? "Open" : "Closed")
    }
}

private struct WeakSpotDetail: View {
    let story: WeakSpotStory
    @Environment(AppModel.self) private var model
    @State private var trip: Int?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(alignment: .leading, spacing: MayaSpace.s16) {
            VStack(alignment: .leading, spacing: MayaSpace.s4) {
                Text(story.conclusion)
                    .font(MayaType.voice(20))
                    .foregroundStyle(palette.text)
                if let left = story.timeLeft {
                    Text(left)
                        .font(MayaType.body)
                        .foregroundStyle(palette.text)
                }
                Text(story.next)
                    .font(MayaType.body)
                    .foregroundStyle(palette.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            if story.spot == .coolantLeak {
                TankLog(tank: story.report.tank, synthetic: story.report.synthetic)
            } else if let trace = story.report.watch(story.spot)?.trace {
                DriftChart(trace: trace, trip: Binding(get: { min(trip ?? trace.lastTrip, trace.lastTrip) }, set: { trip = $0 }))
                Text("Corrected for the weather, so a cold month does not look like wear.")
                    .font(MayaType.caption)
                    .foregroundStyle(palette.muted)
            }
            if let code = story.spot.sensorCode {
                Button { model.showOnCar(code) } label: {
                    HStack(spacing: 6) {
                        Icon(.cube, size: MayaIconSize.small)
                        Text("Show it on the car")
                    }
                }
                .buttonStyle(QuietButtonStyle())
            }
            VStack(alignment: .leading, spacing: MayaSpace.s2) {
                Text("In the drills")
                    .font(MayaType.legend)
                    .foregroundStyle(palette.faint)
                Text([story.drill, story.drillAlreadyWorn].compactMap(\.self).joined(separator: " "))
                    .font(MayaType.caption)
                    .foregroundStyle(palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// The owner's looks at the tank, and a place to add one.
private struct TankLog: View {
    let tank: FailureReport.Tank
    let synthetic: Bool
    @Environment(AppModel.self) private var model
    @State private var level = 70.0
    @State private var toppedUp = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(alignment: .leading, spacing: MayaSpace.s16) {
            if !tank.checks.isEmpty { history(palette) }
            if synthetic {
                Text("Hide the demo data to write down your own readings.")
                    .font(MayaType.caption)
                    .foregroundStyle(palette.muted)
            } else {
                HStack(spacing: MayaSpace.s12) {
                    Text("MIN").font(MayaType.legend).foregroundStyle(palette.muted)
                    Slider(value: $level, in: 0...100)
                        .frame(width: 220)
                        .accessibilityLabel("Coolant level between MIN and MAX")
                        .accessibilityValue("\(Int(level)) percent of the way to MAX")
                    Text("MAX").font(MayaType.legend).foregroundStyle(palette.muted)
                    Toggle("I just topped it up", isOn: $toppedUp)
                        .toggleStyle(.checkbox)
                        .font(MayaType.body)
                }
                HStack(spacing: MayaSpace.s12) {
                    Button("Save today's level") {
                        Task {
                            await model.saveTankCheck(level: level.rounded(), toppedUp: toppedUp)
                            toppedUp = false
                        }
                    }
                    .buttonStyle(LotusButtonStyle())
                    if !tank.checks.isEmpty {
                        Button("Remove the last one") { Task { await model.removeLastTankCheck() } }
                            .buttonStyle(QuietButtonStyle())
                    }
                }
            }
        }
    }

    /// Up to the last dozen looks as levels in a tank, MIN at the bottom and MAX at the top.
    private func history(_ palette: MayaPalette) -> some View {
        let shown = Array(tank.checks.suffix(12))
        return HStack(alignment: .top, spacing: MayaSpace.s8) {
            VStack(alignment: .trailing) {
                Text("MAX")
                Spacer()
                Text("MIN")
            }
            .font(MayaType.legend)
            .foregroundStyle(palette.faint)
            .frame(height: 72)
            ForEach(shown.indices, id: \.self) { index in
                let check = shown[index]
                let judged = index == shown.count - 1 && (tank.state ?? .steady) >= .watch
                VStack(spacing: MayaSpace.s4) {
                    RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous)
                        .fill(palette.text.opacity(0.06))
                        .frame(width: 32, height: 72)
                        .overlay(alignment: .bottom) {
                            Rectangle()
                                .fill(judged ? palette.watch : palette.faint)
                                .frame(height: max(72 * check.level / 100, 2))
                        }
                        .clipShape(RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous))
                    Text(check.toppedUp ? "Filled" : index == 0 && shown.count == tank.checks.count ? "Start" : "Day \(check.day)")
                        .font(MayaType.legend)
                        .foregroundStyle(palette.faint)
                        .fixedSize()
                        .frame(width: 44)
                }
                .help("\(Int(check.level)) percent of the way from MIN to MAX")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Coolant level at each look")
        .accessibilityValue(shown.map { "\(Int($0.level)) percent" }.joined(separator: ", "))
    }
}
