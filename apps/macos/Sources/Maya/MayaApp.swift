import AppKit
import MayaKit
import SwiftUI

@main
struct MayaApp: App {
    @State private var model = AppModel()

    init() {
        // Launched via `swift run` there is no bundle; make the window come forward.
        NSApplication.shared.setActivationPolicy(.regular)
        if let iconUrl = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let icon = NSImage(contentsOf: iconUrl) {
            NSApplication.shared.applicationIconImage = icon
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .frame(minWidth: 1100, minHeight: 700)
                .environment(model)
                .task {
                    #if DEBUG
                    if let dir = ProcessInfo.processInfo.environment["MAYA_SNAPSHOT_DIR"], !dir.isEmpty {
                        await captureReview(model, directory: dir)
                        NSApplication.shared.terminate(nil)
                        return
                    }
                    #endif
                    await model.connectAutomatically()
                    if model.frames.isEmpty, let idle = model.fixtures.first(where: { $0.hasSuffix("mqb-idle.jsonl") }) ?? model.fixtures.first {
                        await model.loadFixture(idle)
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    model.disconnect()
                }
        }
        .windowStyle(.automatic)
        .windowToolbarStyle(.unified)
        .commands { ShellCommands(model: model) }
        .defaultSize(width: 1280, height: 820)
    }
}

#if DEBUG
@MainActor
private func captureReview(_ model: AppModel, directory: String) async {
    let dark = NSAppearance(named: .darkAqua)
    NSApp.appearance = dark
    await model.connectAutomatically()
    guard let idle = model.fixtures.first(where: { $0.hasSuffix("mqb-idle.jsonl") }) ?? model.fixtures.first else {
        fputs("snapshot no fixture\n", stderr)
        return
    }
    await model.loadFixture(idle)
    model.selection = .overview
    model.palettePresented = false
    model.rightColumnMode = .inspector
    capture(directory, "review-home-replay")
    if let scroll = NSApp.windows.compactMap({ $0.contentView }).first.flatMap(findScrollView) {
        scroll.contentView.scroll(to: NSPoint(x: 0, y: 760))
        scroll.reflectScrolledClipView(scroll.contentView)
        capture(directory, "review-home-lower")
        scroll.contentView.scroll(to: .zero)
    }

    if ProcessInfo.processInfo.environment["MAYA_CAPTURE_WEAK_SPOTS"] != nil {
        await captureWeakSpots(model, directory)
        return
    }
    if ProcessInfo.processInfo.environment["MAYA_CAPTURE_CAR"] != nil {
        await captureCar(model, directory)
        return
    }
    await captureCar(model, directory)
    await captureWeakSpots(model, directory)
    for item in [SidebarItem.liveData, .faults, .modules, .planned, .settings] {
        model.selection = item
        capture(directory, "screen-\(item.rawValue.replacingOccurrences(of: " ", with: "-").lowercased())")
    }
    if let traffic = model.fixtures.first(where: { $0.hasSuffix("mqb-traffic.jsonl") }) {
        await model.loadFixture(traffic)
    }
    model.selection = .observability
    await model.refreshObservability()
    capture(directory, "observability-dark")
    let savedMap = model.observabilityMap
    model.observabilityMap = nil
    model.observabilityError = "maya-core did not answer. Check that the service is running."
    capture(directory, "observability-error")
    model.observabilityError = nil
    model.observabilityMap = savedMap
    await model.setDemoFindings(true)
    model.selection = .overview
    capture(directory, "home-findings-demo")
    model.openInsight("long_term_fuel_trim")
    capture(directory, "insights-drifting", height: 1250)
    model.insightTrip = 98
    capture(directory, "insights-replay", height: 1250)
    model.openInsight("warmup_duration_s")
    capture(directory, "insights-checking", height: 1250)
    model.openInsight("clutch_engagement_point")
    capture(directory, "insights-dropped", height: 1250)
    model.rightColumnMode = .inspector
    model.rightColumnVisible = true
    capture(directory, "insights-narrow", width: 1100, height: 1250)
    model.rightColumnVisible = false
    NSApp.appearance = NSAppearance(named: .aqua)
    model.openInsight("long_term_fuel_trim")
    capture(directory, "insights-drifting-light", height: 1250)
    NSApp.appearance = dark
    await model.setDemoFindings(false)
    capture(directory, "home-findings-empty")
    model.selection = .insights
    capture(directory, "insights-empty")
    model.selection = .twin
    await model.refreshTwin()
    capture(directory, "twin-empty")
    await model.rehearse("Make the indicator blink five times instead of three")
    capture(directory, "twin-plan-matched")
    await model.rehearse("disable the traction control")
    capture(directory, "twin-plan-no-match")
    await model.rollbackTwin()
    await model.rehearse("Make the indicator blink five times instead of three")
    NSApp.appearance = NSAppearance(named: .aqua)
    capture(directory, "twin-plan-matched-light")
    await model.rollbackTwin()
    model.selection = .observability
    capture(directory, "observability-light")
    await model.setDemoFindings(true)
    model.selection = .overview
    capture(directory, "home-findings-demo-light")
    await model.setDemoFindings(false)
    NSApp.appearance = dark
    if let idle = model.fixtures.first(where: { $0.hasSuffix("mqb-idle.jsonl") }) ?? model.fixtures.first {
        await model.loadFixture(idle)
    }
    model.selection = .diagnostics
    await model.runDiagnostics("normal")
    capture(directory, "diagnostics-normal")
    await model.runDiagnostics("endless_pending")
    capture(directory, "diagnostics-endless-pending")
    if let traffic = model.fixtures.first(where: { $0.hasSuffix("mqb-traffic.jsonl") }) {
        await model.loadFixture(traffic)
        model.diagShowsDryRun = true
        await model.runDryRun()
        capture(directory, "dryrun-traffic")
    }
    if let tester = model.fixtures.first(where: { $0.hasSuffix("mqb-with-tester.jsonl") }) {
        await model.loadFixture(tester)
        await model.runDryRun()
        capture(directory, "dryrun-other-tester")
        model.selection = .liveData
        capture(directory, "monitor-traffic")
    }
    model.diagShowsDryRun = false
    if let idle = model.fixtures.first(where: { $0.hasSuffix("mqb-idle.jsonl") }) {
        await model.loadFixture(idle)
    }
    model.selection = .overview

    model.palettePresented = true
    capture(directory, "review-palette")
    model.palettePresented = false

    model.selection = .health
    model.inspect(.coolantTemp, label: "Coolant")
    capture(directory, "review-inspector-unavailable")

    model.inspect(.rxRate, label: "CAN RX rate")
    capture(directory, "review-inspector-1000")

    let gap = 2_000_000
    let spaced = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("maya-spaced-2ms.jsonl")
    let text = """
    {"schema_version":1,"kind":"maya.raw_can","write_capable":false}
    {"timestamp_ns":0,"direction":"rx","channel":"obd_can","arbitration_id":256,"extended":false,"dlc":8,"data_hex":"0000000000000000","remote":false}
    {"timestamp_ns":\(gap),"direction":"rx","channel":"obd_can","arbitration_id":256,"extended":false,"dlc":8,"data_hex":"0000000000000000","remote":false}
    """
    try? text.write(to: spaced, atomically: true, encoding: .utf8)
    await model.loadFixture(spaced.path)
    capture(directory, "review-inspector-500")

    model.showAsk(query: "What is coolant doing")
    capture(directory, "review-ask")

    NSApp.appearance = NSAppearance(named: .aqua)
    model.selection = .overview
    model.rightColumnMode = .ask
    model.rightColumnVisible = true
    capture(directory, "review-light-home")
    // The smallest window with the inspector open is the tightest layout there is.
    for item in [SidebarItem.liveData, .observability, .twin, .diagnostics, .overview] {
        model.selection = item
        capture(directory, "smallest-\(item.displayLabel.lowercased())", width: 1100, height: 700)
    }

    model.disconnect()
    model.ipcState = .error("maya-daemon is not running")
    model.selection = .overview
    capture(directory, "review-core-offline")
}

@MainActor
private func findScrollView(_ view: NSView) -> NSScrollView? {
    // The Home canvas is the widest vertical scroll view in the window.
    var found: [NSScrollView] = []
    func walk(_ v: NSView) {
        if let s = v as? NSScrollView, s.hasVerticalScroller || s.documentView != nil { found.append(s) }
        v.subviews.forEach(walk)
    }
    walk(view)
    return found.max { $0.frame.width < $1.frame.width }
}

@MainActor
private func capture(_ directory: String, _ name: String, width: CGFloat = 1280, height: CGFloat = 860) {
    let dir = URL(fileURLWithPath: directory, isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    pumpRunLoop(times: 16)
    let windows = NSApp.windows.filter { ($0.contentView?.bounds.width ?? 0) > 400 }
    guard let window = windows.max(by: { $0.frame.width < $1.frame.width }) else {
        fputs("snapshot no window \(name)\n", stderr)
        return
    }
    window.appearance = NSApp.appearance
    window.setFrame(NSRect(x: 40, y: 40, width: width, height: height), display: true)
    window.makeKeyAndOrderFront(nil)
    pumpRunLoop(times: 30)
    guard let frameView = window.contentView?.superview else { return }
    carStage(in: frameView)?.settle()
    pumpRunLoop(times: 4)
    frameView.layoutSubtreeIfNeeded()
    let bounds = frameView.bounds
    guard let cached = cachedDisplay(frameView) else { return }
    guard let png = cached.representation(using: .png, properties: [:]) else { return }
    try? png.write(to: dir.appendingPathComponent("\(name).png"))
    fputs("snapshot wrote \(name) \(Int(bounds.width))x\(Int(bounds.height)) \(png.count)\n", stderr)
}

/// Health on the whole car, on two sensors, painted, and in light.
@MainActor
private func captureWeakSpots(_ model: AppModel, _ directory: String) async {
    let dark = NSApp.appearance
    model.selection = .health
    _ = await CarModel.load()
    await model.refreshFailures()
    model.weakSpot = .coolantLeak
    await pause()
    capture(directory, "weak-no-data", height: 2000)
    await model.setDemoFindings(true)
    for spot in WeakSpot.allCases {
        model.weakSpot = spot
        await pause()
        capture(directory, "weak-\(spot.rawValue)", height: 2000)
    }
    model.selection = .overview
    await pause()
    capture(directory, "weak-home", height: 1250)
    model.selection = .health
    model.weakSpot = .gearboxPressure
    NSApp.appearance = NSAppearance(named: .aqua)
    model.carSensor = "G270"
    await pause()
    capture(directory, "weak-light", height: 2000)
    NSApp.appearance = dark
    model.carSensor = nil
    model.weakSpot = nil
    await model.setDemoFindings(false)
}

@MainActor
private func captureCar(_ model: AppModel, _ directory: String) async {
    let dark = NSApp.appearance
    model.selection = .health
    model.carSensor = nil
    _ = await CarModel.load()
    await pause()
    capture(directory, "car-empty", height: 1000)
    await model.setDemoFindings(true)
    await pause()
    capture(directory, "car-whole", height: 1000)
    for code in ["G62", "G39", "G46", "G61"] {
        model.carSensor = code
        await pause()
        capture(directory, "car-\(code)", height: 1000)
    }
    model.carSensor = nil
    model.carPainted = true
    await pause()
    capture(directory, "car-painted", height: 1000)
    NSApp.appearance = NSAppearance(named: .aqua)
    await pause()
    capture(directory, "car-painted-light", height: 1000)
    model.carPainted = false
    await pause()
    capture(directory, "car-whole-light", height: 1000)
    model.carSensor = "G62"
    await pause()
    capture(directory, "car-G62-light", height: 1000)
    NSApp.appearance = dark
    model.carSensor = nil
    model.openInsight("coolant_temperature")
    capture(directory, "car-insight", height: 1250)
    model.selection = .settings
    model.backup.pose(account: nil, words: nil, kept: false, inDrive: 0, note: nil)
    await pause()
    capture(directory, "drive-off")
    model.backup.pose(account: "you@example.com", words: RecoveryKey.words(RecoveryKey.make()), kept: false, inDrive: 0, note: nil)
    await pause()
    capture(directory, "drive-key")
    model.backup.pose(account: "you@example.com", words: nil, kept: true, inDrive: 12, note: "It works. A test file went to Drive, came back the same, and was removed.")
    await pause()
    capture(directory, "drive-on")
    model.backup.pose(account: nil, words: nil, kept: false, inDrive: 0, note: nil)
    await model.setDemoFindings(false)
}

/// Long enough for the page to take in a change.
@MainActor
private func pause() async { try? await Task.sleep(for: .milliseconds(400)) }

@MainActor
private func carStage(in view: NSView) -> CarStageView? {
    (view as? CarStageView) ?? view.subviews.lazy.compactMap { carStage(in: $0) }.first
}

@MainActor
private func cachedDisplay(_ view: NSView) -> NSBitmapImageRep? {
    guard let cached = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
    // Metal content is left out of a cached display, so the car is put there as a picture.
    let stage = carStage(in: view)
    let picture = stage.map { stage in
        let picture = NSImageView(image: stage.settledPicture())
        picture.frame = stage.bounds
        stage.addSubview(picture)
        return picture
    }
    view.cacheDisplay(in: view.bounds, to: cached)
    picture?.removeFromSuperview()
    return cached
}

@MainActor
private func pumpRunLoop(times: Int) {
    for _ in 0..<times {
        RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.05))
    }
}
#endif
