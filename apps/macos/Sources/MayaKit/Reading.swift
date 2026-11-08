import Foundation

/// Where a displayed value came from. Every figure Maya shows carries one of these,
/// so a view can never present an invented number as if it were measured.
/// See docs/PRD-maya-experience.md §3.
public enum Provenance: String, Sendable, CaseIterable {
    /// Measured from the bus (or replay of it) moments ago.
    case live
    /// From a stored session, not the current stream.
    case recorded
    /// From a recording file loaded for replay, such as a synthetic fixture.
    /// Not a capture from this car, so never evidence about it.
    case replay
    /// Derived by Maya from history (e.g. a personal baseline band).
    case learned
    /// Static reference data: a spec sheet, manual or vehicle profile.
    case reference
    /// No trustworthy source exists right now. The UI shows an em dash and the reason.
    case unavailable
}

/// Machine state of a reading. Colour in the UI follows this, never decoration.
public enum ReadingState: String, Sendable, CaseIterable {
    case ok, watch, outOfRange, fault, inactive, unknown
}

/// The chain a value can be traced back to. All fields are optional because
/// different sources fill different parts (a fixture-derived rate has no ECU).
public struct ReadingSource: Equatable, Sendable {
    public var ecu: String?
    public var canId: String?
    /// UDS DID or OBD PID, when the value was requested rather than broadcast.
    public var identifier: String?
    /// Vehicle pack or computation that produced the value, e.g. "frames/span".
    public var definition: String?

    public init(ecu: String? = nil, canId: String? = nil, identifier: String? = nil, definition: String? = nil) {
        self.ecu = ecu
        self.canId = canId
        self.identifier = identifier
        self.definition = definition
    }

    /// One-line human summary for the Inspector, e.g. "ECU 01 · 0x288 · frames/span".
    public var summary: String {
        [ecu.map { "ECU \($0)" }, canId, identifier, definition]
            .compactMap { $0 }
            .joined(separator: ", ")
    }
}

/// A single displayable value with its provenance. Views render `Reading`s,
/// never bare literals; `scripts/check_no_literals.sh` guards that rule.
public struct Reading: Equatable, Sendable {
    public static let placeholder = "—"

    public let value: Double?
    public let text: String?
    public let unit: String?
    public let provenance: Provenance
    public let source: ReadingSource?
    public let observedAt: Date?
    public let state: ReadingState
    public let unavailableReason: String?

    public init(
        value: Double? = nil,
        text: String? = nil,
        unit: String? = nil,
        provenance: Provenance,
        source: ReadingSource? = nil,
        observedAt: Date? = nil,
        state: ReadingState = .unknown,
        unavailableReason: String? = nil
    ) {
        // An unavailable reading must not smuggle a value through: drop it.
        let isUnavailable = provenance == .unavailable || (value == nil && text == nil)
        self.value = isUnavailable ? nil : value
        self.text = isUnavailable ? nil : text
        self.unit = unit
        self.provenance = isUnavailable ? .unavailable : provenance
        self.source = source
        self.observedAt = isUnavailable ? nil : observedAt
        self.state = isUnavailable ? .unknown : state
        self.unavailableReason = isUnavailable ? (unavailableReason ?? "No data source") : nil
    }

    /// The honest "we don't know" value, with the reason shown to the user.
    public static func unavailable(_ reason: String, unit: String? = nil) -> Reading {
        Reading(unit: unit, provenance: .unavailable, unavailableReason: reason)
    }

    public var isAvailable: Bool { provenance != .unavailable }

    /// The number (or text) without the unit, as shown in a large value slot.
    public var displayValue: String {
        guard isAvailable else { return Self.placeholder }
        if let text { return text }
        guard let value else { return Self.placeholder }
        return Reading.format(value, unit: unit)
    }

    /// Value and unit together, e.g. "14.1 V", "24.2%", or "—".
    public var displayText: String {
        guard isAvailable, value != nil, let unit, !unit.isEmpty else { return displayValue }
        return unit == "%" ? "\(displayValue)%" : "\(displayValue) \(unit)"
    }

    /// Spoken form for VoiceOver.
    public func accessibilityText(label: String) -> String {
        guard isAvailable else { return "\(label), unavailable. \(unavailableReason ?? "")" }
        return "\(label) \(displayText), \(provenance.rawValue)"
    }

    static func format(_ value: Double, unit: String?) -> String {
        let digits = fractionDigits(for: unit, value: value)
        return value.formatted(.number.precision(.fractionLength(digits)).grouping(.automatic))
    }

    /// How many decimals a value shows, by unit.
    static func fractionDigits(for unit: String?, value: Double) -> Int {
        // Precision follows what is meaningful to the eye and stays calm at 10 Hz.
        switch unit {
        case "V", "km/l":
            return 1 // 12.4 vs 12.6 V is the healthy/weak line
        case "%":
            return abs(value) < 10 ? 1 : 0
        case "bar":
            return abs(value) < 10 ? 2 : 0 // boost 0.85 bar vs rail 140 bar
        case "mΩ", "km":
            return 1
        case "°C", "°F", "RPM", "rpm", "Hz", "kbps", "km/h", "ms", "Nm", "kW", nil:
            return 0
        default:
            return 1
        }
    }
}
