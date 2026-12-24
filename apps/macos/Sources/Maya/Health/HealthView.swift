import MayaKit
import MayaUI
import SwiftUI

/// Health (PRD §6.2): the systems Maya will watch and the signals in each, with an honest
/// count of how many can be read today. The reason they can't is said once, in the heading.
struct HealthView: View {
    @Environment(AppModel.self) private var model
    @State private var selected = HealthSystem.all[0].id
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let systems = HealthSystem.all
        let current = systems.first { $0.id == selected } ?? systems[0]
        let signals = systems.flatMap { $0.signals(model) }
        let readable = signals.filter(\.reading.isAvailable).count
        Page(
            item: .health,
            subtitle: "The systems Maya will watch. Reading them needs a signal pack that decodes this car's broadcasts, so each value shows a dash until there is one."
        ) {
            StatusCapsule("\(readable) of \(signals.count) signals readable", tone: readable == 0 ? .info : .ok)
        } content: {
            HStack(alignment: .top, spacing: MayaSpace.s24) {
                systemList(systems)
                    .frame(width: 232)
                SystemDetail(system: current)
                    .id(current.id)
                    .transition(MayaMotion.rise(reduceMotion))
            }
            .animation(MayaMotion.choose(MayaMotion.screen, reduceMotion: reduceMotion), value: selected)
        }
    }

    private func systemList(_ systems: [HealthSystem]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(systems) { system in
                SystemRow(system: system, isSelected: system.id == selected) { selected = system.id }
            }
        }
    }
}

private struct SystemRow: View {
    var system: HealthSystem
    var isSelected: Bool
    var select: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let signals = system.signals(model)
        Button(action: select) {
            HStack(spacing: MayaSpace.s12) {
                Icon(system.icon, size: 20)
                    .foregroundStyle(isSelected ? palette.lotus : palette.muted)
                VStack(alignment: .leading, spacing: 2) {
                    Text(system.name)
                        .font(MayaType.body)
                        .foregroundStyle(isSelected ? palette.text : palette.muted)
                    Text("\(signals.filter(\.reading.isAvailable).count) of \(signals.count) readable")
                        .font(MayaType.caption)
                        .monospacedDigit()
                        .foregroundStyle(palette.faint)
                }
                Spacer(minLength: 0)
            }
            .padding(MayaSpace.s12)
            .mayaSelectionChrome(isSelected: isSelected)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .mayaHover()
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SystemDetail: View {
    var system: HealthSystem
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        Card(role: .hero) {
            VStack(alignment: .leading, spacing: MayaSpace.s16) {
                VStack(alignment: .leading, spacing: MayaSpace.s4) {
                    Text(system.name)
                        .font(MayaType.headline)
                        .foregroundStyle(palette.text)
                    Text(system.purpose)
                        .font(MayaType.body)
                        .lineSpacing(3)
                        .foregroundStyle(palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                RuledRows(system.signals(model)) { signal in
                    KVRow(label: signal.label, reading: signal.reading, key: signal.key, showsReason: false)
                }
                if let module = system.module {
                    Text("Reported by \(module)")
                        .font(MayaType.caption)
                        .foregroundStyle(palette.faint)
                }
            }
            .padding(MayaSpace.s20)
            .frame(maxWidth: .infinity, alignment: .leading)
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
    var icon: IconName
    var purpose: String
    /// The controller that reports these signals, when that is certain from the module map.
    var module: String?
    var rows: @MainActor (AppModel) -> [Signal]

    func signals(_ model: AppModel) -> [Signal] { rows(model) }

    static let all: [HealthSystem] = [
        HealthSystem(
            id: "electrical",
            name: "Battery and electrical",
            icon: .carBattery,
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
            icon: .thermometerSimple,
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
            icon: .gearFine,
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
