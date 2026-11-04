import MayaKit

extension SidebarItem {
    var iconName: String {
        switch self {
        case .overview: return "house.fill"
        case .health: return "heart.fill"
        case .liveData: return "waveform.path.ecg"
        case .faults: return "stethoscope"
        case .modules: return "cpu"
        case .features: return "slider.horizontal.3"
        case .changes: return "clock.arrow.circlepath"
        case .research: return "lightbulb.fill"
        case .maintenance: return "wrench.and.screwdriver.fill"
        case .replay: return "play.rectangle.fill"
        case .settings: return "gearshape.fill"
        }
    }

    var displayLabel: String {
        switch self {
        case .overview: return "Home"
        case .health: return "Health"
        case .liveData: return "Live Data"
        case .faults: return "Diagnostics"
        case .modules: return "Modules"
        case .features: return "Features"
        case .changes: return "Changes"
        case .research: return "Insights"
        case .maintenance: return "Maintenance"
        case .replay: return "Replay Lab"
        case .settings: return "Settings"
        }
    }
}
