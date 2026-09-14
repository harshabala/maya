import SwiftUI

@main
struct MayaApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
        }
        .windowStyle(.automatic)
        .defaultSize(width: 1100, height: 720)
    }
}
