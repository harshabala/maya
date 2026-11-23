import Foundation

/// Direction filter for frames already in a recording. Option values match the
/// file's direction field. Labels name that field, not a transmit Maya performed.
public enum RecordingDirection {
    public static let options = ["ALL", "RX", "TX"]

    public static func label(_ raw: String) -> String {
        switch raw.uppercased() {
        case "ALL": return "All"
        case "RX": return "Recorded RX"
        case "TX": return "Recorded TX"
        default: return raw
        }
    }

    public static let help = "Direction marked in the recording. Maya did not transmit these frames."
}
