import Foundation

/// Faint suffix for a recorded reading, as in PRD §3.1 ("· 3h ago").
public enum RecordedAge {
    public static func suffix(from observedAt: Date?, now: Date = Date()) -> String? {
        guard let observedAt else { return nil }
        let elapsed = now.timeIntervalSince(observedAt)
        if elapsed < 60 { return "· just now" }
        if elapsed < 3_600 {
            return "· \(max(1, Int(elapsed / 60)))m ago"
        }
        if elapsed < 86_400 {
            return "· \(max(1, Int(elapsed / 3_600)))h ago"
        }
        return "· \(max(1, Int(elapsed / 86_400)))d ago"
    }
}
