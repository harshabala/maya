import MayaKit
import MayaUI
import SwiftUI

/// Health (PRD §6.2), Phase 0: the system tree and the signals in each system, with an
/// honest count of how many can be read today. None can until a signal pack exists, and
/// the page says so once, instead of on every row.
struct HealthView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @State private var selected = HealthSystem.all[0].id
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let systems = HealthSystem.all
        let current = systems.first { $0.id == selected } ?? systems[0]
        ScrollView {
            VStack(alignment: .leading, spacing: MayaSpace.s20) {
                VStack(alignment: .leading, spacing: MayaSpace.s4) {
                    Text("Health")
                        .font(MayaType.title)
                        .foregroundStyle(palette.text)
                    Text("Every system Maya will watch, and the signals in each. Nothing here is decoded yet: each value waits for a signal pack for this car, and shows a dash until then.")
                        .font(MayaType.body)
                        .foregroundStyle(palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                summary(systems, palette)
                HStack(alignment: .top, spacing: MayaSpace.s16) {
                    systemList(systems, palette)
                        .frame(width: 250)
                    SystemDetail(system: current)
                        .id(current.id)
                        .transition(MayaMotion.rise(reduceMotion))
                }
                .animation(MayaMotion.choose(MayaMotion.screen, reduceMotion: reduceMotion), value: selected)
            }
            .padding(.horizontal, MayaSpace.s24)
            .padding(.vertical, MayaSpace.s20)
            .frame(maxWidth: 1180, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    private func summary(_ systems: [HealthSystem], _ palette: MayaPalette) -> some View {
        let signals = systems.flatMap { $0.signals(model) }
        let readable = signals.filter { $0.reading.isAvailable }.count
        return Card {
            HStack(spacing: 0) {
                fact("Systems", "\(systems.count)", palette)
                Rectangle().fill(palette.hairline).frame(width: 1)
                fact("Signals readable", "\(readable) of \(signals.count)", palette)
                Rectangle().fill(palette.hairline).frame(width: 1)
                VStack(alignment: .leading, spacing: MayaSpace.s4) {
                    Text("What unlocks them").font(MayaType.legend).foregroundStyle(palette.muted)
                    Text("A vehicle signal pack that decodes this car's broadcasts, then diagnostic reads once ADR-015 gate C is signed.")
                        .font(MayaType.caption)
                        .foregroundStyle(palette.faint)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(MayaSpace.s16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func fact(_ label: String, _ value: String, _ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: MayaSpace.s4) {
            Text(label).font(MayaType.legend).foregroundStyle(palette.muted)
            Text(value).font(.system(size: 22, weight: .light)).monospacedDigit().foregroundStyle(palette.text)
        }
        .padding(MayaSpace.s16)
        .frame(width: 180, alignment: .leading)
    }

    private func systemList(_ systems: [HealthSystem], _ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(systems) { system in
                let isSelected = system.id == selected
                let signals = system.signals(model)
                Button {
                    selected = system.id
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: system.icon)
                            .font(.system(size: 13))
                            .frame(width: 18)
                            .foregroundStyle(isSelected ? palette.lotus : palette.faint)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(system.name)
                                .font(isSelected ? MayaType.bodyEmphasis : MayaType.body)
                                .foregroundStyle(isSelected ? palette.text : palette.muted)
                            Text("\(signals.filter { $0.reading.isAvailable }.count) of \(signals.count) readable")
                                .font(MayaType.caption)
                                .monospacedDigit()
                                .foregroundStyle(palette.faint)
                        }
                        Spacer()
                        Circle()
                            .strokeBorder(palette.faint, lineWidth: 1)
                            .frame(width: 7, height: 7)
                            .help("State unknown: nothing decoded yet")
                    }
                    .padding(.horizontal, MayaSpace.s12)
                    .padding(.vertical, MayaSpace.s8)
                    .mayaSelectionChrome(isSelected: isSelected)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .mayaHover()
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}

private struct SystemDetail: View {
    var system: HealthSystem
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        Card {
            VStack(alignment: .leading, spacing: MayaSpace.s16) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: MayaSpace.s4) {
                        Text(system.name)
                            .font(MayaType.title)
                            .foregroundStyle(palette.text)
                        Text(system.purpose)
                            .font(MayaType.body)
                            .foregroundStyle(palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: MayaSpace.s16)
                    StateChip(.unknown)
                }
                if let module = system.module {
                    HStack(spacing: MayaSpace.s8) {
                        Image(systemName: "cpu").font(.system(size: 11)).foregroundStyle(palette.faint)
                        Text("Reported by \(module)")
                            .font(MayaType.caption)
                            .foregroundStyle(palette.muted)
                    }
                }
                let signals = system.signals(model)
                VStack(spacing: 0) {
                    ForEach(Array(signals.enumerated()), id: \.element.id) { index, signal in
                        KVRow(label: signal.label, reading: signal.reading, key: signal.key, showsReason: false)
                        if index < signals.count - 1 {
                            Rectangle().fill(palette.hairline).frame(height: 1).padding(.horizontal, MayaSpace.s8)
                        }
                    }
                }
                .padding(.horizontal, -MayaSpace.s8)
                Text("Click any value to see why it is unavailable and what would provide it.")
                    .font(MayaType.caption)
                    .foregroundStyle(palette.faint)
            }
            .padding(MayaSpace.s20)
        }
    }
}

/// A system on the Health page and the signals Maya will read for it.
@MainActor
struct HealthSystem: Identifiable {
    struct Signal: Identifiable {
        var label: String
        var reading: Reading
        var key: ReadingKey
        var id: String { label }
    }

    var id: String
    var name: String
    var icon: String
    var purpose: String
    /// The controller that reports these signals, when that is certain from the module map.
    var module: String?
    var rows: @MainActor (AppModel) -> [Signal]

    func signals(_ model: AppModel) -> [Signal] { rows(model) }

    static let all: [HealthSystem] = [
        HealthSystem(
            id: "electrical",
            name: "Battery and electrical",
            icon: "bolt.car",
            purpose: "Starting power, charging and resting drain. Early warning for a weak battery before it strands the car.",
            module: nil,
            rows: { m in
                [
                    Signal(label: "Terminal 30 voltage", reading: m.batteryVoltage, key: .batteryVoltage),
                    Signal(label: "Battery state of health", reading: m.undecoded(unit: "%"), key: .undecoded(unit: "%")),
                    Signal(label: "Resting voltage, key off", reading: m.undecoded(unit: "V"), key: .undecoded(unit: "V")),
                    Signal(label: "Internal resistance", reading: m.undecoded(unit: "mΩ"), key: .undecoded(unit: "mΩ")),
                ]
            }
        ),
        HealthSystem(
            id: "cooling",
            name: "Cooling and lubrication",
            icon: "thermometer.medium",
            purpose: "How quickly the engine reaches temperature and how steadily it holds it. Drift here is often the first sign of a thermostat or pump issue.",
            module: "Engine (01)",
            rows: { m in
                [
                    Signal(label: "Engine coolant temperature", reading: m.coolantTemp, key: .coolantTemp),
                    Signal(label: "Engine oil temperature", reading: m.oilTemp, key: .oilTemp),
                    Signal(label: "Intake air temperature", reading: m.undecoded(unit: "°C"), key: .undecoded(unit: "°C")),
                    Signal(label: "Radiator fan duty cycle", reading: m.undecoded(unit: "%"), key: .undecoded(unit: "%")),
                ]
            }
        ),
        HealthSystem(
            id: "transmission",
            name: "Transmission",
            icon: "gearshape.2",
            purpose: "The 7-speed DSG's clutches and mechatronics. Slip and temperature trends show wear long before shifting feels different.",
            module: "Automatic transmission (02)",
            rows: { m in
                [
                    Signal(label: "Clutch K1 slip speed", reading: m.undecoded(unit: "RPM"), key: .undecoded(unit: "RPM")),
                    Signal(label: "Clutch K2 slip speed", reading: m.undecoded(unit: "RPM"), key: .undecoded(unit: "RPM")),
                    Signal(label: "Mechatronics hydraulic pressure", reading: m.undecoded(unit: "bar"), key: .undecoded(unit: "bar")),
                    Signal(label: "Transmission fluid temperature", reading: m.undecoded(unit: "°C"), key: .undecoded(unit: "°C")),
                ]
            }
        ),
    ]
}
