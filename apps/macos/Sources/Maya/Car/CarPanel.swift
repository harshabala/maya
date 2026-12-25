import MayaKit
import MayaUI
import SwiftUI

/// Beside the car: the sensor under the pointer, or what Maya makes of the car as a whole.
struct CarPanel: View {
    let sensor: CarSensor?
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(alignment: .leading, spacing: MayaSpace.s16) {
            if let sensor { one(sensor, palette) } else { whole(palette) }
        }
        .padding(MayaSpace.s20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: The whole car

    @ViewBuilder
    private func whole(_ palette: MayaPalette) -> some View {
        let drifting = CarSensor.all.filter { (model.verdict($0) ?? .steady) >= .watch }
        Text(summary(drifting.count))
            .font(MayaType.voice(20))
            .foregroundStyle(palette.text)
            .fixedSize(horizontal: false, vertical: true)
        Text("Hover over a sensor to see what it does and how it reaches me. Click to go to it.")
            .font(MayaType.body)
            .foregroundStyle(palette.muted)
            .fixedSize(horizontal: false, vertical: true)
        VStack(spacing: MayaSpace.s2) {
            ForEach(drifting) { sensor in
                Button { model.carSensor = sensor.code } label: {
                    HStack(spacing: MayaSpace.s8) {
                        Icon((model.verdict(sensor) ?? .steady).icon, size: MayaIconSize.regular)
                            .foregroundStyle(palette.tone((model.verdict(sensor) ?? .steady).tone))
                        Text(sensor.name)
                            .font(MayaType.body)
                            .foregroundStyle(palette.text)
                        Spacer(minLength: 0)
                        Icon(.caretRight, size: MayaIconSize.small).foregroundStyle(palette.faint)
                    }
                    .padding(MayaSpace.s8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableButtonStyle())
                .mayaRowHover()
            }
        }
        Spacer(minLength: 0)
        Text("I drew this car and placed its sensors from the maker's training manuals. Nothing here was measured on yours.")
            .font(MayaType.caption)
            .foregroundStyle(palette.faint)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func summary(_ count: Int) -> String {
        guard !model.sensors.isEmpty else { return "I can't read these sensors yet." }
        switch count {
        case 0: return "Every sensor I watch is steady."
        case 1: return "One sensor needs a look."
        default:
            let words = NumberFormatter.localizedString(from: count as NSNumber, number: .spellOut)
            return "\(words.prefix(1).uppercased())\(words.dropFirst()) sensors need a look."
        }
    }

    // MARK: One sensor

    @ViewBuilder
    private func one(_ sensor: CarSensor, _ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: MayaSpace.s4) {
            HStack(alignment: .firstTextBaseline, spacing: MayaSpace.s8) {
                Text(sensor.name)
                    .font(MayaType.headline)
                    .foregroundStyle(palette.text)
                Spacer(minLength: 0)
                Text(sensor.code)
                    .font(MayaType.code)
                    .foregroundStyle(palette.faint)
            }
            Text(sensor.purpose)
                .font(MayaType.body)
                .foregroundStyle(palette.muted)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        if let spot = model.weakSpot(on: sensor), let report = model.failureReport {
            weakSpot(WeakSpotStory(spot: spot, report: report), palette)
        } else {
            finding(sensor, palette)
        }
        fact("How it measures", sensor.measures, palette)
        VStack(alignment: .leading, spacing: MayaSpace.s8) {
            Text("How it's connected")
                .font(MayaType.legend)
                .foregroundStyle(palette.faint)
            Route(steps: sensor.path)
        }
        Spacer(minLength: 0)
        Text("Typical for this engine and gearbox. Not confirmed on your car.")
            .font(MayaType.caption)
            .foregroundStyle(palette.faint)
            .fixedSize(horizontal: false, vertical: true)
            .help(CarSensor.sources.map { "\($0.title): \($0.url)" }.joined(separator: "\n"))
    }

    private func weakSpot(_ story: WeakSpotStory, _ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: MayaSpace.s8) {
            StatusCapsule(story.label, tone: (story.report.state(story.spot) ?? .steady).tone)
            VStack(alignment: .leading, spacing: MayaSpace.s2) {
                Text(story.spot.name).font(MayaType.bodyEmphasis)
                Text(story.conclusion).font(MayaType.body)
            }
            .foregroundStyle(palette.text)
            .fixedSize(horizontal: false, vertical: true)
            Text("Open it below for the full history.")
                .font(MayaType.caption)
                .foregroundStyle(palette.muted)
        }
    }

    /// What Maya has noticed, else the live value or a plain statement that there is none.
    @ViewBuilder
    private func finding(_ sensor: CarSensor, _ palette: MayaPalette) -> some View {
        let watched = model.watched(sensor).filter { model.setAsideReason($0) == nil }
        if let worst = watched.max(by: { $0.latest < $1.latest }), worst.latest >= .watch {
            let trace = worst.traces[0]
            let thinking = SensorThinking(
                sensor: worst, trace: trace, trip: trace.lastTrip, confirmTrips: model.insightReport?.confirmTrips ?? 0
            )
            VStack(alignment: .leading, spacing: MayaSpace.s8) {
                HStack(spacing: MayaSpace.s8) {
                    StatusCapsule(worst.latest.label, tone: worst.latest.tone)
                    if let points = Self.points(thinking.pointsTo) {
                        Text(points)
                            .font(MayaType.caption)
                            .foregroundStyle(palette.muted)
                    }
                }
                VStack(alignment: .leading, spacing: MayaSpace.s2) {
                    if worst.name != sensor.name { Text(worst.name).font(MayaType.bodyEmphasis) }
                    Text(thinking.conclusion).font(MayaType.body)
                }
                .foregroundStyle(palette.text)
                .fixedSize(horizontal: false, vertical: true)
                Button("See how I got here") { model.openInsight(worst.id) }
                    .buttonStyle(QuietButtonStyle())
            }
        } else if let steady = watched.first, let last = steady.traces.first?.points.last {
            fact("Latest trip", "\(steady.traces[0].formatted(last.median)). \(steady.latest.label).", palette)
        } else {
            let reading = model.reading(for: sensor.reading)
            fact("Now", reading.isAvailable ? reading.displayText : "I can't read this one yet.", palette)
        }
    }

    private static func points(_ reading: SensorTrace.CrossCheck.Reading?) -> String? {
        switch reading {
        case .alone: return "Points to the sensor"
        case .together: return "Points to the car"
        case .unclear, nil: return nil
        }
    }

    private func fact(_ label: String, _ text: String, _ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: MayaSpace.s2) {
            Text(label)
                .font(MayaType.legend)
                .foregroundStyle(palette.faint)
            Text(text)
                .font(MayaType.body)
                .foregroundStyle(palette.text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The stops a reading makes, with what carries it between them.
private struct Route: View {
    let steps: [ConnectionStep]
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(steps) { step in
                if let via = step.via {
                    HStack(spacing: MayaSpace.s8) {
                        Rectangle().fill(palette.lotus).frame(width: 2, height: 20).frame(width: 9)
                        Text(via)
                            .font(MayaType.caption)
                            .foregroundStyle(palette.faint)
                    }
                }
                HStack(spacing: MayaSpace.s8) {
                    Circle().fill(palette.lotus).frame(width: 9, height: 9)
                    Text(step.name)
                        .font(MayaType.body)
                        .foregroundStyle(palette.text)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
