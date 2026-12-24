import MayaKit
import SwiftUI

/// One Phosphor icon, drawn as a vector. It takes the foreground style of what it sits in.
/// Decorative by default: the words beside it, or the button's label, carry the meaning.
public struct Icon: View {
    private let name: IconName
    private let size: CGFloat

    public init(_ name: IconName, size: CGFloat = MayaIconSize.regular) {
        self.name = name
        self.size = size
    }

    public var body: some View {
        PhosphorShape(name: name, bold: size <= MayaIconSize.small)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// An icon and its words, spaced the same way in every button.
public struct IconLabel: View {
    private let title: String
    private let icon: IconName

    public init(_ title: String, icon: IconName) {
        self.title = title
        self.icon = icon
    }

    public var body: some View {
        HStack(spacing: 6) {
            Icon(icon, size: 14)
            Text(title)
        }
    }
}

struct PhosphorShape: Shape {
    var name: IconName
    var bold: Bool

    /// Phosphor draws on a 256 unit square.
    private static let grid: CGFloat = 256

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / Self.grid
        return PhosphorCache.path(name, bold: bold)
            .applying(CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: scale, y: scale))
    }
}

/// Parsed drawings, kept so scrolling a list never parses one twice.
enum PhosphorCache {
    private struct Key: Hashable {
        var name: IconName
        var bold: Bool
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var paths: [Key: Path] = [:]

    static func path(_ name: IconName, bold: Bool) -> Path {
        lock.lock()
        defer { lock.unlock() }
        let key = Key(name: name, bold: bold)
        if let known = paths[key] { return known }
        let source = PhosphorPaths.all[name]
        let parsed = parse((bold ? source?.bold : source?.regular) ?? "")
        paths[key] = parsed
        return parsed
    }

    /// Reads the absolute M, L, C and Z segments that `scripts/phosphor.py` writes.
    static func parse(_ data: String) -> Path {
        var path = Path()
        var index = data.startIndex
        while index < data.endIndex {
            let command = data[index]
            let start = data.index(after: index)
            let end = data[start...].firstIndex(where: \.isLetter) ?? data.endIndex
            let n = data[start..<end].split(separator: " ").compactMap { Double($0) }
            switch (command, n.count) {
            case ("M", 2): path.move(to: CGPoint(x: n[0], y: n[1]))
            case ("L", 2): path.addLine(to: CGPoint(x: n[0], y: n[1]))
            case ("C", 6):
                path.addCurve(
                    to: CGPoint(x: n[4], y: n[5]),
                    control1: CGPoint(x: n[0], y: n[1]),
                    control2: CGPoint(x: n[2], y: n[3])
                )
            case ("Z", 0): path.closeSubpath()
            default: assertionFailure("Unreadable icon segment \(command)")
            }
            index = end
        }
        return path
    }
}
