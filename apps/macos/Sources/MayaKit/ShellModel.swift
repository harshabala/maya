import Foundation

/// One sidebar row.
public struct SidebarEntry: Equatable, Identifiable, Sendable {
    public var section: String
    public var item: SidebarItem

    public var id: String { item.rawValue }

    public init(section: String, item: SidebarItem) {
        self.section = section
        self.item = item
    }
}

extension SidebarItem {
    /// Destinations the sidebar and the command palette may show. Every one has something
    /// real on it; work that has no data yet is listed once, on Planned.
    public static func sidebarEntries(developerMode: Bool) -> [SidebarEntry] {
        var entries: [SidebarEntry] = [
            SidebarEntry(section: "", item: .overview),
            SidebarEntry(section: "Understand", item: .health),
            SidebarEntry(section: "Understand", item: .insights),
            SidebarEntry(section: "Understand", item: .liveData),
            SidebarEntry(section: "Understand", item: .observability),
            SidebarEntry(section: "Diagnose", item: .faults),
            SidebarEntry(section: "Diagnose", item: .diagnostics),
            SidebarEntry(section: "Diagnose", item: .twin),
            SidebarEntry(section: "Diagnose", item: .modules),
            SidebarEntry(section: "", item: .planned),
            SidebarEntry(section: "", item: .settings),
        ]
        if developerMode {
            entries.append(SidebarEntry(section: "Developer", item: .replay))
        }
        return entries
    }

    public var icon: IconName {
        switch self {
        case .overview: return .house
        case .health: return .heartbeat
        case .insights: return .lightbulb
        case .liveData: return .waveform
        case .observability: return .binoculars
        case .faults: return .stethoscope
        case .diagnostics: return .flask
        case .twin: return .cube
        case .modules: return .circuitry
        case .planned: return .signpost
        case .replay: return .filmStrip
        case .settings: return .gearSix
        }
    }

    /// Sentence-case sidebar label, which is also the page's title. Faults is not Diagnostics.
    public var displayLabel: String {
        switch self {
        case .overview: return "Home"
        case .health: return "Health"
        case .insights: return "Insights"
        case .liveData: return "Live"
        case .observability: return "Observability"
        case .faults: return "Faults"
        case .diagnostics: return "Diagnostics"
        case .twin: return "Twin"
        case .modules: return "Modules"
        case .planned: return "Planned"
        case .replay: return "Replay lab"
        case .settings: return "Settings"
        }
    }
}

/// A profile column. Every field except the nickname can be null.
public enum ProfileField: String, Equatable, Sendable {
    case nickname
    case make
    case model
    case generation
    case modelYear
    case engine
    case transmission
    case platform
    case profileKind
}

/// Which reading the Inspector is showing. The value is resolved on each render,
/// so a later fixture load cannot leave a stale copy on screen.
public enum ReadingKey: Equatable, Sendable {
    case batteryVoltage
    case coolantTemp
    case oilTemp
    case activeDtcs
    case rxRate
    case busLoad
    case sessionBitrate
    case idsSeen
    case profile(ProfileField)
    /// A signal this phase cannot decode. The unit is part of the identity.
    case undecoded(unit: String?)
    /// A click that had no key. This copy does not track later changes.
    case frozen(Reading)
}

/// The reading currently open in the Inspector. One selection for the whole window.
public struct InspectedReading: Equatable, Sendable, Identifiable {
    public var key: ReadingKey
    public var label: String

    public var id: String { label }

    public init(key: ReadingKey, label: String) {
        self.key = key
        self.label = label
    }
}

public enum RightColumnMode: String, Sendable {
    case inspector
    case ask
}

/// Subsequence match. An empty query matches everything. Nil means no match.
public enum CommandMatch {
    public static func score(query: String, text: String) -> Int? {
        let needle = Array(query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
        if needle.isEmpty { return 1 }
        let hay = Array(text.lowercased())
        var index = 0
        var score = 0
        var streak = 0
        for character in needle {
            var found = false
            while index < hay.count {
                let current = hay[index]
                index += 1
                if current == character {
                    streak += 1
                    score += streak
                    found = true
                    break
                }
                streak = 0
            }
            if !found { return nil }
        }
        return score
    }
}

public struct PaletteCommand: Equatable, Identifiable, Sendable {
    public enum Action: Equatable, Sendable {
        case go(SidebarItem)
        case loadFixture(String)
        case pauseStream
        case ask(String)
    }

    public var id: String
    public var title: String
    public var subtitle: String?
    public var action: Action

    public init(id: String, title: String, subtitle: String? = nil, action: Action) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.action = action
    }
}

public enum PaletteCommands {
    /// Go-to rows, then fixture loads, then pause. Ask Maya is always the last row.
    public static func list(
        destinations: [SidebarEntry],
        fixtures: [String],
        query: String,
        streamPaused: Bool
    ) -> [PaletteCommand] {
        var commands: [PaletteCommand] = destinations.map { entry in
            PaletteCommand(
                id: "go-\(entry.item.rawValue)",
                title: entry.item.displayLabel,
                subtitle: entry.section.isEmpty ? nil : entry.section,
                action: .go(entry.item)
            )
        }
        for path in fixtures {
            let name = URL(fileURLWithPath: path).lastPathComponent
            commands.append(
                PaletteCommand(
                    id: "fixture-\(path)",
                    title: name,
                    subtitle: "Load replay fixture",
                    action: .loadFixture(path)
                )
            )
        }
        commands.append(
            PaletteCommand(
                id: "pause",
                title: streamPaused ? "Resume stream" : "Pause stream",
                subtitle: "Live",
                action: .pauseStream
            )
        )
        let filtered = commands.filter { command in
            if CommandMatch.score(query: query, text: command.title) != nil { return true }
            if let subtitle = command.subtitle, CommandMatch.score(query: query, text: subtitle) != nil {
                return true
            }
            return false
        }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let askTitle = trimmed.isEmpty ? "Ask Maya" : "Ask Maya: \(trimmed)"
        let ask = PaletteCommand(id: "ask", title: askTitle, subtitle: "Ask", action: .ask(trimmed))
        return filtered + [ask]
    }
}
