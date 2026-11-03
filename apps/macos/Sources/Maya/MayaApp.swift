import AppKit
import MayaKit
import SwiftUI

@main
struct MayaApp: App {
    @State private var model = AppModel()

    init() {
        // Launched via `swift run` there is no bundle; make the window come forward.
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .environment(model)
                .task {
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
        .defaultSize(width: 1280, height: 820)
    }
}
