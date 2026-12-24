/// Every icon in the app, named as Phosphor names it. The drawings are generated from this
/// list by `scripts/phosphor.py`, so adding an icon is one line here and one command.
/// SF Symbols are not used: `scripts/check_design.py` fails on them.
public enum IconName: String, CaseIterable, Sendable {
    case arrowDownLeft = "arrow-down-left"
    case arrowElbowDownLeft = "arrow-elbow-down-left"
    case arrowLeft = "arrow-left"
    case arrowRight = "arrow-right"
    case arrowUp = "arrow-up"
    case arrowUpRight = "arrow-up-right"
    case arrowsSplit = "arrows-split"
    case binoculars
    case books
    case broadcast
    case carBattery = "car-battery"
    case caretRight = "caret-right"
    case chartLineUp = "chart-line-up"
    case check
    case checkCircle = "check-circle"
    case circuitry
    case clockCounterClockwise = "clock-counter-clockwise"
    case cube
    case cursorClick = "cursor-click"
    case copy
    case diamond
    case engine
    case eye
    case eyeSlash = "eye-slash"
    case filmStrip = "film-strip"
    case flask
    case gearFine = "gear-fine"
    case gearSix = "gear-six"
    case handPalm = "hand-palm"
    case heartbeat
    case hourglass
    case house
    case lightbulb
    case listBullets = "list-bullets"
    case lockSimple = "lock-simple"
    case lockSimpleOpen = "lock-simple-open"
    case magnifyingGlass = "magnifying-glass"
    case minusCircle = "minus-circle"
    case pause
    case pauseCircle = "pause-circle"
    case play
    case plugs
    case power
    case question
    case record
    case ruler
    case scales
    case roadHorizon = "road-horizon"
    case sealCheck = "seal-check"
    case sidebarSimple = "sidebar-simple"
    case signpost
    case stethoscope
    case thermometerSimple = "thermometer-simple"
    case tire
    case warning
    case warningCircle = "warning-circle"
    case waveform
    case waveformSlash = "waveform-slash"
    case wrench
    case x
    case xCircle = "x-circle"
}
