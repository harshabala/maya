import MayaKit
import SwiftUI

private struct InspectReadingKey: EnvironmentKey {
    static let defaultValue: (String, Reading) -> Void = { _, _ in }
}

private struct InspectKeyKey: EnvironmentKey {
    static let defaultValue: (ReadingKey, String) -> Void = { _, _ in }
}

extension EnvironmentValues {
    /// Called when a value with no stable key is clicked. The default does nothing,
    /// so a `ValueView` can render without an app model.
    public var inspectReading: (String, Reading) -> Void {
        get { self[InspectReadingKey.self] }
        set { self[InspectReadingKey.self] = newValue }
    }

    /// Called when a value carries a `ReadingKey`. The app resolves that key on each render.
    public var inspectKey: (ReadingKey, String) -> Void {
        get { self[InspectKeyKey.self] }
        set { self[InspectKeyKey.self] = newValue }
    }
}
