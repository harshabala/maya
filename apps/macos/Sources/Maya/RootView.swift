import MayaKit
import MayaUI
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(spacing: 0) {
            GlobalAppHeader()
            HStack(spacing: 0) {
                MayaSidebar(selection: Bindable(model).selection)
                    .frame(width: 200)
                Group {
                    switch model.selection {
                    case .overview:
                        DiagnosticOverviewView()
                    case .health:
                        EnhancedHealthView()
                    case .liveData:
                        EnhancedLiveDataView()
                    case .faults:
                        EnhancedFaultsView()
                    case .modules:
                        EnhancedModulesView()
                    case .replay:
                        EnhancedReplayLabView()
                    default:
                        VStack(spacing: MayaSpace.s12) {
                            Text(model.selection.displayLabel)
                                .font(MayaType.headline)
                                .foregroundStyle(palette.text)
                            Text("Passive read-only observation mode. Bus write methods are disabled by compile-time tripwire.")
                                .font(MayaType.body)
                                .foregroundStyle(palette.muted)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 400)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                DiagnosticCopilotPanel()
                    .frame(width: 320)
            }
            TechnicalStatusBar()
        }
        .background(palette.background.ignoresSafeArea())
    }
}

struct GlobalAppHeader: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        let palette = MayaPalette(colorScheme)
        @Bindable var model = model
        HStack(spacing: MayaSpace.s16) {
            Spacer().frame(width: 68)
            Text("Škoda Octavia 5E · 1.8 TSI MQB")
                .font(MayaType.body)
                .foregroundStyle(palette.text)
            Spacer()
            HStack(spacing: MayaSpace.s8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.muted)
                TextField("Search diagnostics, DTCs, CAN IDs...", text: $model.omnibarQuery)
                    .textFieldStyle(.plain)
                    .font(MayaType.body)
                    .foregroundStyle(palette.text)
                    .focused($isSearchFocused)
                    .accessibilityLabel("Search diagnostics, DTCs, or ask Maya")
                    .onSubmit {
                        if !model.omnibarQuery.isEmpty {
                            model.sendCopilotQuery(model.omnibarQuery)
                            model.omnibarQuery = ""
                        }
                    }
                Text("⌘K")
                    .font(MayaType.caption)
                    .foregroundStyle(palette.muted)
                    .padding(.horizontal, MayaSpace.s8)
                    .padding(.vertical, 2)
                    .background(palette.raised)
                    .clipShape(Capsule())
            }
            .padding(.horizontal, MayaSpace.s12)
            .padding(.vertical, MayaSpace.s8)
            .frame(width: 360)
            .mayaControlChrome(focused: isSearchFocused)
            Spacer()
            HStack(spacing: MayaSpace.s8) {
                Circle()
                    .fill(model.ipcState == .connected ? MayaPalette.ok : palette.faint)
                    .frame(width: 6, height: 6)
                Text(model.ipcState == .connected ? "Observer · TX disabled · Tripwire active" : "Disconnected · Core offline")
                    .font(MayaType.caption)
                    .foregroundStyle(palette.muted)
            }
            .padding(.trailing, MayaSpace.s16)
        }
        .frame(height: 48)
        .padding(.horizontal, MayaSpace.s16)
        .background(palette.background)
        .overlay(alignment: .bottom) {
            Rectangle().fill(palette.hairline).frame(height: 1)
        }
    }
}

struct LotusLogoShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        let cx = rect.midX
        let base = rect.maxY - h * 0.12
        path.move(to: CGPoint(x: cx, y: base))
        path.addQuadCurve(to: CGPoint(x: cx, y: rect.minY), control: CGPoint(x: cx - w * 0.18, y: base - h * 0.55))
        path.addQuadCurve(to: CGPoint(x: cx, y: base), control: CGPoint(x: cx + w * 0.18, y: base - h * 0.55))
        path.move(to: CGPoint(x: cx, y: base))
        path.addQuadCurve(to: CGPoint(x: cx - w * 0.28, y: rect.minY + h * 0.22), control: CGPoint(x: cx - w * 0.35, y: base - h * 0.42))
        path.addQuadCurve(to: CGPoint(x: cx, y: base), control: CGPoint(x: cx - w * 0.10, y: base - h * 0.35))
        path.move(to: CGPoint(x: cx, y: base))
        path.addQuadCurve(to: CGPoint(x: cx + w * 0.28, y: rect.minY + h * 0.22), control: CGPoint(x: cx + w * 0.10, y: base - h * 0.35))
        path.addQuadCurve(to: CGPoint(x: cx, y: base), control: CGPoint(x: cx + w * 0.35, y: base - h * 0.42))
        return path
    }
}

struct MayaSidebar: View {
    @Binding var selection: SidebarItem
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: MayaSpace.s8) {
                LotusLogoShape()
                    .stroke(palette.lotus, lineWidth: 1.2)
                    .frame(width: 16, height: 14)
                Text("Maya")
                    .font(MayaType.headline)
                    .foregroundStyle(palette.text)
                Spacer()
                Text("MQB")
                    .font(MayaType.code)
                    .foregroundStyle(palette.faint)
            }
            .padding(.horizontal, MayaSpace.s16)
            .padding(.top, MayaSpace.s16)
            .padding(.bottom, MayaSpace.s12)
            Rectangle().fill(palette.hairline).frame(height: 1)
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(SidebarItem.allCases) { item in
                        let isSelected = selection == item
                        Button {
                            selection = item
                        } label: {
                            HStack(spacing: MayaSpace.s8) {
                                Image(systemName: item.iconName)
                                    .font(.system(size: 13))
                                    .frame(width: 16, height: 16)
                                    .foregroundStyle(isSelected ? palette.lotus : palette.muted)
                                Text(item.displayLabel)
                                    .font(MayaType.body)
                                    .foregroundStyle(isSelected ? palette.text : palette.muted)
                                Spacer()
                            }
                            .padding(.horizontal, MayaSpace.s8)
                            .frame(height: 32)
                            .mayaSelectionChrome(isSelected: isSelected)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Navigate to \(item.displayLabel)")
                    }
                }
                .padding(MayaSpace.s8)
            }
            Spacer()
            VStack(alignment: .leading, spacing: MayaSpace.s4) {
                Rectangle().fill(palette.hairline).frame(height: 1)
                SectionHeader("Vehicle link")
                KVRow(label: "Chassis", value: "5E · MQB", compact: true)
                KVRow(label: "Adapter", value: model.sourceLabel, compact: true)
                KVRow(label: "Bus interlock", value: "TX Inhibited", compact: true)
            }
            .padding(.horizontal, MayaSpace.s8)
            .padding(.bottom, MayaSpace.s12)
        }
        .background(palette.background)
        .overlay(alignment: .trailing) {
            Rectangle().fill(palette.hairline).frame(width: 1)
        }
    }
}

struct DiagnosticOverviewView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        ScrollView {
            VStack(alignment: .leading, spacing: MayaSpace.s16) {
                VStack(alignment: .leading, spacing: MayaSpace.s4) {
                    Text("System diagnostic overview")
                        .font(MayaType.headline)
                        .foregroundStyle(palette.text)
                    Text("Observer only. Undecoded signals stay unavailable until a vehicle signal pack exists.")
                        .font(MayaType.body)
                        .foregroundStyle(palette.muted)
                }
                DiagnosticMetricTilesGrid()
                HStack(alignment: .top, spacing: MayaSpace.s16) {
                    ControllerTopologyCard().frame(maxWidth: .infinity)
                    VehicleSpecificationCard().frame(maxWidth: .infinity)
                }
                DiagnosticEventsLogCard()
            }
            .padding(MayaSpace.s16)
        }
        .background(palette.background)
    }
}

struct DiagnosticMetricTilesGrid: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Grid(alignment: .topLeading, horizontalSpacing: MayaSpace.s12, verticalSpacing: MayaSpace.s12) {
            GridRow {
                metric("Battery voltage", model.batteryVoltage)
                metric("Coolant", model.coolantTemp)
                metric("Oil temperature", model.oilTemp)
            }
            GridRow {
                metric("CAN RX rate", model.rxRate)
                metric("Active DTCs", model.activeDtcs)
                metric("Bus load", model.busLoad)
            }
        }
    }

    private func metric(_ label: String, _ reading: Reading) -> some View {
        Card {
            ValueView(reading: reading, label: label)
                .padding(MayaSpace.s16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct ControllerTopologyCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: MayaSpace.s8) {
                SectionHeader("Controller topology", subtitle: "MQB")
                    .padding(.horizontal, MayaSpace.s12)
                    .padding(.top, MayaSpace.s12)
                ModuleMapList(map: model.moduleMap, connected: model.isConnected)
                    .padding(.bottom, MayaSpace.s8)
            }
        }
    }
}

struct ModuleMapList: View {
    let map: ModuleMap?
    let connected: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(alignment: .leading, spacing: MayaSpace.s8) {
            if let map {
                if !map.authoritative {
                    Text("Expected from profile, not yet confirmed")
                        .font(MayaType.caption)
                        .foregroundStyle(palette.muted)
                        .padding(.horizontal, MayaSpace.s12)
                }
                if let note = map.note, !note.isEmpty {
                    Text(note)
                        .font(MayaType.caption)
                        .foregroundStyle(palette.faint)
                        .padding(.horizontal, MayaSpace.s12)
                }
                if map.modules.isEmpty {
                    EmptyState(reason: "The profile lists no modules.")
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(map.modules.enumerated()), id: \.element.id) { index, module in
                            ProfileModuleRow(module: module)
                            if index < map.modules.count - 1 {
                                Rectangle().fill(palette.hairline).frame(height: 1)
                            }
                        }
                    }
                }
            } else {
                EmptyState(reason: connected ? "Module map has not been loaded." : "Not connected")
            }
        }
    }
}

struct ProfileModuleRow: View {
    let module: ProfileModule
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        HStack(spacing: MayaSpace.s8) {
            Text(module.logicalAddress)
                .font(MayaType.code)
                .foregroundStyle(palette.text)
                .frame(width: 28, alignment: .leading)
            Text(module.role)
                .font(MayaType.body)
                .foregroundStyle(palette.text)
            Spacer()
        }
        .padding(.horizontal, MayaSpace.s12)
        .padding(.vertical, MayaSpace.s8)
        .accessibilityLabel("\(module.role), address \(module.logicalAddress), expected from profile")
    }
}

struct VehicleSpecificationCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        Card {
            VStack(alignment: .leading, spacing: MayaSpace.s4) {
                SectionHeader("Hardware specification")
                    .padding(.horizontal, MayaSpace.s12)
                    .padding(.top, MayaSpace.s12)
                KVRow(label: "Platform", value: "MQB (Chassis 5E)")
                Rectangle().fill(palette.hairline).frame(height: 1)
                KVRow(label: "Engine", value: "1.8 TSI EA888 Gen3 (CJSA)")
                Rectangle().fill(palette.hairline).frame(height: 1)
                KVRow(label: "Transmission", value: "7-Speed DSG (DQ200 0CW)")
                Rectangle().fill(palette.hairline).frame(height: 1)
                KVRow(label: "Diagnostic protocol", value: "Passive CAN observation")
                Rectangle().fill(palette.hairline).frame(height: 1)
                KVRow(label: "Bus bitrate", reading: model.sessionBitrate)
                Rectangle().fill(palette.hairline).frame(height: 1)
                KVRow(label: "Safety interlock", value: "Compile-Time TX Interlock")
            }
            .padding(.bottom, MayaSpace.s8)
        }
    }
}

struct DiagnosticEventsLogCard: View {
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: MayaSpace.s4) {
                SectionHeader("Recent diagnostic events")
                    .padding(.horizontal, MayaSpace.s12)
                    .padding(.top, MayaSpace.s12)
                EmptyState(reason: "No diagnostic events recorded.")
            }
        }
    }
}

struct EnhancedHealthView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        ScrollView {
            VStack(alignment: .leading, spacing: MayaSpace.s16) {
                VStack(alignment: .leading, spacing: MayaSpace.s4) {
                    Text("Subsystem health")
                        .font(MayaType.headline)
                        .foregroundStyle(palette.text)
                    Text("These signals are not decoded yet. Each one stays unavailable until a vehicle signal pack exists.")
                        .font(MayaType.body)
                        .foregroundStyle(palette.muted)
                }
                healthGroup("Battery and electrical", rows: [
                    ("Terminal 30 voltage", model.batteryVoltage),
                    ("Battery state of health", model.undecoded(unit: "%")),
                    ("Resting voltage, key off", model.undecoded(unit: "V")),
                    ("Internal resistance", model.undecoded(unit: "mΩ")),
                ])
                healthGroup("Thermal regulation", rows: [
                    ("Engine coolant temperature", model.coolantTemp),
                    ("Engine oil temperature", model.oilTemp),
                    ("Intake air temperature", model.undecoded(unit: "°C")),
                    ("Radiator fan duty cycle", model.undecoded(unit: "%")),
                ])
                healthGroup("Transmission clutch status", rows: [
                    ("Clutch K1 slip speed", model.undecoded(unit: "RPM")),
                    ("Clutch K2 slip speed", model.undecoded(unit: "RPM")),
                    ("Mechatronics hydraulic pressure", model.undecoded(unit: "bar")),
                    ("Transmission fluid temperature", model.undecoded(unit: "°C")),
                ])
            }
            .padding(MayaSpace.s16)
        }
        .background(palette.background)
    }

    private func healthGroup(_ title: String, rows: [(String, Reading)]) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(title)
                    .padding(.horizontal, MayaSpace.s12)
                    .padding(.top, MayaSpace.s12)
                    .padding(.bottom, MayaSpace.s8)
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    KVRow(label: row.0, reading: row.1)
                    if index < rows.count - 1 {
                        Rectangle().fill(MayaPalette(colorScheme).hairline).frame(height: 1)
                    }
                }
            }
            .padding(.bottom, MayaSpace.s8)
        }
    }
}

struct EnhancedFaultsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        ScrollView {
            VStack(alignment: .leading, spacing: MayaSpace.s16) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: MayaSpace.s4) {
                        Text("Diagnostic trouble codes")
                            .font(MayaType.headline)
                            .foregroundStyle(palette.text)
                        Text("Fault memory is not read in this phase. There is no DTC count to show.")
                            .font(MayaType.body)
                            .foregroundStyle(palette.muted)
                    }
                    Spacer()
                    ValueView(reading: model.activeDtcs, label: "Active faults", scale: .inline)
                }
                Card {
                    VStack(alignment: .leading, spacing: 0) {
                        SectionHeader("ECU fault memory")
                            .padding(.horizontal, MayaSpace.s12)
                            .padding(.top, MayaSpace.s12)
                        EmptyState(reason: model.activeDtcs.unavailableReason ?? AppModel.signalPackReason)
                    }
                }
                Card {
                    VStack(alignment: .leading, spacing: 0) {
                        SectionHeader("Freeze-frame parameters")
                            .padding(.horizontal, MayaSpace.s12)
                            .padding(.top, MayaSpace.s12)
                        KVRow(label: "Engine speed at capture", reading: model.undecoded(unit: "RPM"))
                        Rectangle().fill(palette.hairline).frame(height: 1)
                        KVRow(label: "Coolant temperature", reading: model.coolantTemp)
                        Rectangle().fill(palette.hairline).frame(height: 1)
                        KVRow(label: "High pressure fuel rail", reading: model.undecoded(unit: "bar"))
                    }
                    .padding(.bottom, MayaSpace.s8)
                }
            }
            .padding(MayaSpace.s16)
        }
        .background(palette.background)
    }
}

struct EnhancedModulesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        ScrollView {
            VStack(alignment: .leading, spacing: MayaSpace.s16) {
                VStack(alignment: .leading, spacing: MayaSpace.s4) {
                    Text("ECU gateway modules")
                        .font(MayaType.headline)
                        .foregroundStyle(palette.text)
                    Text("Addresses and roles from the core module map. Part numbers and coding are not read.")
                        .font(MayaType.body)
                        .foregroundStyle(palette.muted)
                }
                Card {
                    VStack(alignment: .leading, spacing: MayaSpace.s8) {
                        SectionHeader("Profile module map")
                            .padding(.horizontal, MayaSpace.s12)
                            .padding(.top, MayaSpace.s12)
                        ModuleMapList(map: model.moduleMap, connected: model.isConnected)
                            .padding(.bottom, MayaSpace.s8)
                    }
                }
            }
            .padding(MayaSpace.s16)
        }
        .background(palette.background)
    }
}

struct DiagnosticCopilotPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        @Bindable var model = model
        VStack(spacing: 0) {
            HStack {
                Text("Ask Maya")
                    .font(MayaType.headline)
                    .foregroundStyle(palette.text)
                Spacer()
                Text("Read only")
                    .font(MayaType.caption)
                    .foregroundStyle(palette.faint)
                    .padding(.horizontal, MayaSpace.s8)
                    .padding(.vertical, 2)
                    .mayaBubble()
            }
            .padding(MayaSpace.s16)
            Rectangle().fill(palette.hairline).frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: MayaSpace.s12) {
                    ForEach(model.copilotMessages) { message in
                        if message.sender == "user" {
                            HStack {
                                Spacer()
                                Text(message.text)
                                    .font(MayaType.body)
                                    .foregroundStyle(palette.text)
                                    .padding(MayaSpace.s12)
                                    .mayaBubble()
                            }
                        } else {
                            VStack(alignment: .leading, spacing: MayaSpace.s4) {
                                HStack {
                                    Text("Maya")
                                        .font(MayaType.caption)
                                        .foregroundStyle(palette.lotus)
                                    Spacer()
                                    Text(message.timestamp)
                                        .font(MayaType.caption)
                                        .foregroundStyle(palette.faint)
                                }
                                Text(message.text)
                                    .font(MayaType.body)
                                    .foregroundStyle(palette.text)
                            }
                            .padding(MayaSpace.s12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .mayaBubble(filled: false)
                        }
                    }
                }
                .padding(MayaSpace.s12)
            }
            Rectangle().fill(palette.hairline).frame(height: 1)
            HStack(spacing: MayaSpace.s8) {
                TextField("Ask Maya", text: $model.copilotInputText)
                    .textFieldStyle(.plain)
                    .font(MayaType.body)
                    .foregroundStyle(palette.text)
                    .accessibilityLabel("Query diagnostic trouble codes, telemetry, or ECU parameters")
                    .onSubmit { model.sendCopilotQuery(model.copilotInputText) }
                Button("Ask") { model.sendCopilotQuery(model.copilotInputText) }
                    .buttonStyle(LotusButtonStyle())
                    .disabled(model.copilotInputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel("Submit query")
            }
            .padding(MayaSpace.s12)
        }
        .background(palette.surface)
        .overlay(alignment: .leading) {
            Rectangle().fill(palette.hairline).frame(width: 1)
        }
    }
}

private func statusReading(_ label: String, _ reading: Reading) -> String {
    if reading.isAvailable {
        return "\(label) \(reading.displayText)"
    }
    let reason = reading.unavailableReason ?? "unavailable"
    return "\(label) \(Reading.placeholder) (\(reason))"
}

struct TechnicalStatusBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        HStack(spacing: MayaSpace.s12) {
            Text("Source: \(model.sourceLabel)")
                .lineLimit(1)
            Text("·")
            Text(statusReading("RX", model.rxRate))
                .lineLimit(1)
            Text("·")
            Text(statusReading("Load", model.busLoad))
                .lineLimit(1)
            Spacer()
            Text("Zero-Transmit Interlock Active")
        }
        .font(MayaType.code)
        .foregroundStyle(palette.faint)
        .frame(height: 24)
        .padding(.horizontal, MayaSpace.s16)
        .background(palette.background)
        .overlay(alignment: .top) {
            Rectangle().fill(palette.hairline).frame(height: 1)
        }
    }
}

struct EnhancedLiveDataView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    private var filteredFrames: [FrameRow] {
        model.frames.filter { frame in
            let query = model.liveDataFilterQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let queryMatch = query.isEmpty ||
                frame.arbitrationId.lowercased().contains(query) ||
                frame.dataHex.lowercased().contains(query)
            let directionMatch = model.liveDataDirectionFilter == "ALL" ||
                frame.direction.uppercased() == model.liveDataDirectionFilter
            return queryMatch && directionMatch
        }
    }

    var body: some View {
        let palette = MayaPalette(colorScheme)
        @Bindable var model = model
        VStack(alignment: .leading, spacing: MayaSpace.s12) {
            HStack {
                Text("Live data")
                    .font(MayaType.headline)
                    .foregroundStyle(palette.text)
                Spacer()
                Button {
                    model.isStreamPaused.toggle()
                } label: {
                    Label(model.isStreamPaused ? "Resume" : "Pause", systemImage: model.isStreamPaused ? "play.fill" : "pause.fill")
                        .font(MayaType.caption)
                }
                .buttonStyle(QuietButtonStyle())
                .accessibilityLabel(model.isStreamPaused ? "Resume frame stream" : "Pause frame stream")
                if !model.frames.isEmpty {
                    Text("\(filteredFrames.count)/\(model.frames.count) buffered")
                        .font(MayaType.code)
                        .foregroundStyle(palette.muted)
                        .padding(.horizontal, MayaSpace.s8)
                        .padding(.vertical, 2)
                        .mayaBubble()
                }
            }
            HStack(spacing: MayaSpace.s12) {
                HStack(spacing: MayaSpace.s8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(palette.muted)
                    TextField("Filter by arbitration ID or hex", text: $model.liveDataFilterQuery)
                        .textFieldStyle(.plain)
                        .font(MayaType.code)
                        .foregroundStyle(palette.text)
                        .accessibilityLabel("Filter frames by arbitration ID or hex payload")
                    if !model.liveDataFilterQuery.isEmpty {
                        Button {
                            model.liveDataFilterQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(palette.muted)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, MayaSpace.s8)
                .padding(.vertical, MayaSpace.s4)
                .mayaControlChrome()
                SegmentedPill(["ALL", "RX", "TX"], selection: $model.liveDataDirectionFilter) { $0 }
            }
            if model.frames.isEmpty {
                Card {
                    EmptyState(reason: "No frames yet. Load a fixture in Replay Lab or connect to the bus to stream frames.")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filteredFrames.isEmpty {
                Card {
                    EmptyState(reason: "No frames match this filter.")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Table(filteredFrames) {
                    TableColumn("ID") { row in
                        Text(row.arbitrationId)
                            .font(MayaType.code)
                            .foregroundStyle(palette.text)
                    }
                    .width(min: 80, ideal: 100)
                    TableColumn("DLC") { row in
                        Text("\(row.dlc)")
                            .font(MayaType.code.monospacedDigit())
                            .foregroundStyle(palette.muted)
                    }
                    .width(min: 40, ideal: 50)
                    TableColumn("Data") { row in
                        Text(formatHexPayload(row.dataHex))
                            .font(MayaType.code)
                            .foregroundStyle(palette.text)
                    }
                    .width(min: 160, ideal: 220)
                    TableColumn("Dir") { row in
                        Text(row.direction.uppercased())
                            .font(MayaType.code)
                            .foregroundStyle(palette.text)
                    }
                    .width(min: 50, ideal: 60)
                }
            }
        }
        .padding(MayaSpace.s16)
        .background(palette.background)
    }
}

struct EnhancedReplayLabView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        @Bindable var model = model
        VStack(alignment: .leading, spacing: MayaSpace.s16) {
            HStack {
                Text("Replay lab")
                    .font(MayaType.headline)
                    .foregroundStyle(palette.text)
                Spacer()
                SegmentedPill([0.5, 1.0, 2.0], selection: $model.replayRate) { rate in
                    String(format: "%.1fx", rate)
                }
            }
            Card {
                VStack(alignment: .leading, spacing: MayaSpace.s4) {
                    SectionHeader("Fixtures")
                        .padding(.horizontal, MayaSpace.s12)
                        .padding(.top, MayaSpace.s12)
                    if model.fixtures.isEmpty {
                        EmptyState(reason: "No fixtures found. Add CAN log files (.jsonl) to the fixtures directory to replay them.")
                    } else {
                        ForEach(model.fixtures, id: \.self) { path in
                            let name = URL(fileURLWithPath: path).lastPathComponent
                            HStack {
                                Text(name)
                                    .font(MayaType.code)
                                    .foregroundStyle(palette.text)
                                Spacer()
                                Button("Load") {
                                    Task {
                                        await model.loadFixture(path)
                                        model.selection = .liveData
                                    }
                                }
                                .buttonStyle(QuietButtonStyle())
                                .disabled(model.busy)
                                .accessibilityLabel("Load \(name) fixture")
                            }
                            .padding(.horizontal, MayaSpace.s12)
                            .padding(.vertical, MayaSpace.s8)
                            if path != model.fixtures.last {
                                Rectangle().fill(palette.hairline).frame(height: 1)
                            }
                        }
                    }
                }
                .padding(.bottom, MayaSpace.s8)
            }
            Card {
                VStack(alignment: .leading, spacing: MayaSpace.s4) {
                    SectionHeader("Recorded sessions")
                        .padding(.horizontal, MayaSpace.s12)
                        .padding(.top, MayaSpace.s12)
                    if model.sessions.isEmpty {
                        EmptyState(reason: "No sessions recorded yet.")
                    } else {
                        ForEach(model.sessions) { session in
                            HStack {
                                Text(session.startedAt)
                                    .font(MayaType.code)
                                    .foregroundStyle(palette.text)
                                Spacer()
                                Text("\(session.sourceKind) · \(session.frameCount) frames · RX only")
                                    .font(MayaType.caption)
                                    .foregroundStyle(palette.muted)
                            }
                            .padding(.horizontal, MayaSpace.s12)
                            .padding(.vertical, MayaSpace.s8)
                            if session.id != model.sessions.last?.id {
                                Rectangle().fill(palette.hairline).frame(height: 1)
                            }
                        }
                    }
                }
                .padding(.bottom, MayaSpace.s8)
            }
            Spacer()
        }
        .padding(MayaSpace.s16)
        .background(palette.background)
    }
}

typealias OverviewView = DiagnosticOverviewView
typealias LiveDataView = EnhancedLiveDataView
typealias ReplayLabView = EnhancedReplayLabView
typealias EnhancedOverviewView = DiagnosticOverviewView
typealias HomeIntelligenceView = DiagnosticOverviewView
typealias MayaIntelligenceSidebar = MayaSidebar
typealias GlobalOmnibarHeader = GlobalAppHeader
typealias CopilotIntelligencePanel = DiagnosticCopilotPanel
typealias GlobalProTipFooter = TechnicalStatusBar
