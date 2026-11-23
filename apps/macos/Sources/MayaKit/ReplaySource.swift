import Foundation

/// Shipped fixtures are synthetic. A file the owner loaded from elsewhere is not labelled as one.
public enum ReplaySource {
    public static let syntheticFixtureNames: Set<String> = [
        "mqb-idle.jsonl",
        "generic-obd-idle.jsonl",
        "mqb-traffic.jsonl",
        "mqb-with-tester.jsonl",
    ]

    public static func isSyntheticFixture(_ nameOrPath: String) -> Bool {
        let base = URL(fileURLWithPath: nameOrPath).lastPathComponent
        if syntheticFixtureNames.contains(base) { return true }
        return nameOrPath.contains("/fixtures/simulated/")
    }
}
