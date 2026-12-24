/// A sensor on the car: what it is for, how it measures, and the controller it reports to.
///
/// This describes the engine and gearbox this car should have (1.8 TSI, 7-speed DSG). It is
/// not read from the car, so the app always says it is typical and not confirmed. Positions
/// in the 3D model are drawn, not measured. Sources: `CarSensor.sources`.
public struct CarSensor: Equatable, Identifiable, Sendable {
    public enum System: String, CaseIterable, Sendable {
        case engine = "Engine"
        case cooling = "Cooling and oil"
        case gearbox = "Gearbox"
        case brakes = "Wheels"
        case electrical = "Battery"

        public var icon: IconName {
            switch self {
            case .engine: return .engine
            case .cooling: return .thermometerSimple
            case .gearbox: return .gearFine
            case .brakes: return .tire
            case .electrical: return .carBattery
            }
        }
    }

    /// The maker's component code, which is also the name of its part in the 3D model.
    public var code: String
    public var name: String
    public var system: System
    public var purpose: String
    public var measures: String
    public var controller: CarController
    /// The series in Maya's trips that come from this sensor.
    public var signals: [String] = []
    /// The live value, when a signal pack can decode one.
    public var reading: ReadingKey = .undecoded(unit: nil)
    public var id: String { code }

    public static func named(_ code: String) -> CarSensor? { all.first { $0.code == code } }

    /// The sensors behind a signal. A speed comes from four wheels.
    public static func behind(_ signal: String) -> [CarSensor] { all.filter { $0.signals.contains(signal) } }

    /// Its wire to the controller, then the bus to the gateway, then the socket Maya uses.
    public var path: [ConnectionStep] {
        [
            ConnectionStep(id: code, name: name, via: nil),
            ConnectionStep(id: controller.code, name: controller.name, via: controller.wire),
            ConnectionStep(id: "J533", name: "Gateway", via: controller.bus),
            ConnectionStep(id: "obd", name: "Diagnostic socket, where Maya listens", via: "Diagnostic CAN"),
        ].uniquedByID()
    }
}

/// One stop between a sensor and Maya, and what carries the signal to it.
public struct ConnectionStep: Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var via: String?
}

private extension [ConnectionStep] {
    func uniquedByID() -> [ConnectionStep] {
        var seen = Set<String>()
        return filter { seen.insert($0.id).inserted }
    }
}

public enum CarController: Sendable {
    case engine, gearbox, brakes, gateway

    public var code: String {
        switch self {
        case .engine: return "J623"
        case .gearbox: return "J743"
        case .brakes: return "J104"
        case .gateway: return "J533"
        }
    }

    public var name: String {
        switch self {
        case .engine: return "Engine control unit"
        case .gearbox: return "Gearbox control unit"
        case .brakes: return "Brake control unit"
        case .gateway: return "Gateway"
        }
    }

    /// How a sensor reaches this controller.
    var wire: String {
        switch self {
        case .engine, .brakes: return "Its own wire"
        case .gearbox: return "Inside the gearbox"
        case .gateway: return "LIN, a single slow wire"
        }
    }

    var bus: String { self == .gateway ? "" : "CAN bus" }
}

public extension CarSensor {
    struct Source: Equatable, Sendable {
        public var title: String
        public var url: String
    }

    /// Where the descriptions come from.
    static let sources = [
        Source(title: "Engine training manual, SSP 820533", url: "https://content.datarunners.net/content/SSP/820533.pdf"),
        Source(title: "7-speed DSG training manual, SSP 850123", url: "https://static.nhtsa.gov/odi/tsbs/2012/MC-10156073-9999.pdf"),
        Source(title: "Octavia III manual, battery monitor", url: "https://www.manualslib.com/manual/2115110/Skoda-Octavia-Iii-2013.html?page=25"),
    ]

    private static let speedPurpose = "Counts how fast this wheel turns. The brakes compare all four to catch a wheel that locks or spins."
    private static let speedMeasures = "Magnetic. A ring on the hub passes the sensor and each tooth makes a pulse."

    static let all: [CarSensor] = [
        CarSensor(
            code: "G28", name: "Engine speed", system: .engine,
            purpose: "Tells the engine how fast the crankshaft turns and where it is. Without it the engine can't time the spark.",
            measures: "Magnetic. It counts teeth on a wheel fixed to the crankshaft.",
            controller: .engine, signals: ["engine_rpm"], reading: .undecoded(unit: "RPM")
        ),
        CarSensor(
            code: "G40", name: "Camshaft position", system: .engine,
            purpose: "Tells the engine which cylinder is on its power stroke.",
            measures: "A Hall sensor. A magnet and a toothed wheel switch it on and off.",
            controller: .engine
        ),
        CarSensor(
            code: "G61", name: "Knock sensor", system: .engine,
            purpose: "Listens to the block for fuel burning too early, so the engine can back off before it does harm.",
            measures: "Piezoelectric. A crystal turns vibration straight into a voltage.",
            controller: .engine
        ),
        CarSensor(
            code: "G71", name: "Intake manifold pressure", system: .engine,
            purpose: "Measures the air on its way into the cylinders. An air leak after the throttle shows here first.",
            measures: "Pressure bends a thin membrane, which changes a resistance.",
            controller: .engine, signals: ["intake_manifold_pressure"], reading: .undecoded(unit: "kPa")
        ),
        CarSensor(
            code: "G31", name: "Boost pressure", system: .engine,
            purpose: "Measures the air after the turbocharger and its cooler, so the engine can hold the right boost.",
            measures: "Pressure bends a thin membrane, which changes a resistance.",
            controller: .engine, reading: .undecoded(unit: "kPa")
        ),
        CarSensor(
            code: "G39", name: "Front oxygen sensor", system: .engine,
            purpose: "Smells the exhaust to tell whether the mixture is rich or lean. The fuel trim is worked out from it.",
            measures: "A heated ceramic cell that moves oxygen, bolted into the turbocharger housing.",
            controller: .engine, signals: ["long_term_fuel_trim"], reading: .undecoded(unit: "%")
        ),
        CarSensor(
            code: "G130", name: "Rear oxygen sensor", system: .engine,
            purpose: "Checks the exhaust after the catalytic converter, to see that the converter is doing its work.",
            measures: "A heated ceramic cell whose voltage steps between rich and lean.",
            controller: .engine
        ),
        CarSensor(
            code: "G247", name: "Fuel pressure", system: .engine,
            purpose: "Watches the high-pressure fuel that feeds the injectors.",
            measures: "Pressure bends a thin membrane, which changes a resistance.",
            controller: .engine, reading: .undecoded(unit: "bar")
        ),
        CarSensor(
            code: "G62", name: "Coolant temperature", system: .cooling,
            purpose: "Measures the coolant at the hottest spot in the cylinder head. Fuel, spark and the fan all lean on it.",
            measures: "A thermistor. Its resistance falls as it warms, and it can drift with age.",
            controller: .engine, signals: ["coolant_temperature", "warmup_duration_s"], reading: .coolantTemp
        ),
        CarSensor(
            code: "G83", name: "Radiator outlet temperature", system: .cooling,
            purpose: "Measures the coolant after the radiator. With the coolant sensor it shows how much heat is being shed.",
            measures: "A thermistor. Its resistance falls as it warms, and it can drift with age.",
            controller: .engine, signals: ["radiator_outlet_temperature"], reading: .undecoded(unit: "°C")
        ),
        CarSensor(
            code: "G266", name: "Oil level and temperature", system: .cooling,
            purpose: "Sits in the sump and reports how much oil there is and how warm it is.",
            measures: "I don't have a source for how this one works.",
            controller: .engine, reading: .oilTemp
        ),
        CarSensor(
            code: "G182", name: "Gearbox input speed", system: .gearbox,
            purpose: "Measures speed before the clutches. Compared with the shafts behind them, it shows how much they slip.",
            measures: "A Hall sensor. It is the only gearbox sensor outside the control unit.",
            controller: .gearbox, reading: .undecoded(unit: "RPM")
        ),
        CarSensor(
            code: "G617", name: "Clutch travel", system: .gearbox,
            purpose: "Reports how far the first clutch has moved. If it fails, half of the gears are shut off.",
            measures: "Two coils sense a magnet on the clutch piston without touching it. A second one, G618, does the other clutch.",
            controller: .gearbox, signals: ["clutch_engagement_point"]
        ),
        CarSensor(
            code: "G270", name: "Gearbox oil pressure", system: .gearbox,
            purpose: "Tells the gearbox when to run its pump, so there is always pressure to move the clutches.",
            measures: "Pressure bends a thin membrane, which changes a resistance.",
            controller: .gearbox, reading: .undecoded(unit: "bar")
        ),
        CarSensor(
            code: "G47", name: "Front left wheel speed", system: .brakes, purpose: speedPurpose, measures: speedMeasures,
            controller: .brakes, signals: ["vehicle_speed"], reading: .undecoded(unit: "km/h")
        ),
        CarSensor(
            code: "G45", name: "Front right wheel speed", system: .brakes, purpose: speedPurpose, measures: speedMeasures,
            controller: .brakes, signals: ["vehicle_speed"], reading: .undecoded(unit: "km/h")
        ),
        CarSensor(
            code: "G46", name: "Rear left wheel speed", system: .brakes, purpose: speedPurpose, measures: speedMeasures,
            controller: .brakes, signals: ["vehicle_speed"], reading: .undecoded(unit: "km/h")
        ),
        CarSensor(
            code: "G44", name: "Rear right wheel speed", system: .brakes, purpose: speedPurpose, measures: speedMeasures,
            controller: .brakes, signals: ["vehicle_speed"], reading: .undecoded(unit: "km/h")
        ),
        CarSensor(
            code: "J367", name: "Battery monitor", system: .electrical,
            purpose: "Sits on the battery's negative terminal and reports current, voltage and temperature. It is how a weak battery is seen early.",
            measures: "It measures the current through a known resistance.",
            controller: .gateway, reading: .batteryVoltage
        ),
    ]
}
