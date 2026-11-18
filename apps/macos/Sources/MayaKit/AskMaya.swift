import Foundation

/// One finding the assistant may see. The sentence and rule are already written;
/// this is not a frame, a controller address, or a bus payload.
public struct AssistantFinding: Equatable, Sendable {
    public var id: String
    public var sentence: String
    public var rule: String

    public init(id: String, sentence: String, rule: String) {
        self.id = id
        self.sentence = sentence
        self.rule = rule
    }
}

/// One reading the assistant may see. An unavailable reading has no value text.
public struct AssistantReading: Equatable, Sendable {
    public var id: String
    public var name: String
    public var text: String?
    public var unavailableReason: String?

    public init(id: String, name: String, text: String?, unavailableReason: String?) {
        self.id = id
        self.name = name
        self.text = text
        self.unavailableReason = unavailableReason
    }

    public var isAvailable: Bool { text != nil }

    var citeableText: String { text ?? "" }
}

/// Library text the assistant may see. A manual page is not a measurement of this car,
/// so citing it does not make a car sentence acceptable.
public struct AssistantPassage: Equatable, Sendable {
    public var id: String
    public var title: String
    public var text: String

    public init(id: String, title: String, text: String) {
        self.id = id
        self.title = title
        self.text = text
    }
}

/// The only input an assistant provider may receive (ADR-006). Findings, readings,
/// and library text. There is no field for a frame, an arbitration id, or a payload.
public struct AssistantContext: Equatable, Sendable {
    public var findings: [AssistantFinding]
    public var readings: [AssistantReading]
    public var library: [AssistantPassage]

    public init(findings: [AssistantFinding], readings: [AssistantReading], library: [AssistantPassage]) {
        self.findings = findings
        self.readings = readings
        self.library = library
    }

    /// Text that may be handed to a provider. Built only from the three fields above.
    public var prompt: String {
        var lines: [String] = []
        for finding in findings {
            lines.append("finding \(finding.id): \(finding.sentence) \(finding.rule)")
        }
        for reading in readings {
            if let text = reading.text {
                lines.append("reading \(reading.id) \(reading.name): \(text)")
            } else {
                lines.append("reading \(reading.id) \(reading.name): unavailable. \(reading.unavailableReason ?? "")")
            }
        }
        for passage in library {
            lines.append("library \(passage.id) \(passage.title): \(passage.text)")
        }
        return lines.joined(separator: "\n")
    }

    func finding(_ id: String) -> AssistantFinding? {
        findings.first { $0.id == id }
    }

    func availableReading(_ id: String) -> AssistantReading? {
        readings.first { $0.id == id && $0.isAvailable }
    }
}

/// A model, or a stand-in for one. The only argument is `AssistantContext`, so a
/// provider cannot be handed the raw bus. No implementation in this build calls a network.
public protocol AssistantProvider: Sendable {
    func answer(question: String, context: AssistantContext) -> String
}

public struct AssistantReview: Equatable, Sendable {
    public var accepted: Bool
    public var shown: String
}

/// The app's check. A sentence about the car is shown only if it cites a finding
/// or an available reading that was in the context, and every number in it appears
/// in that cited text. Anything else is replaced with a refusal that does not
/// repeat the rejected sentence.
public enum CitationGate {
    public static let unknownPrefix = "I can't know that yet, because"
    public static let rejection = "I can't show that answer. A sentence about the car did not cite a finding or a reading I have."

    public static func review(_ answer: String, context: AssistantContext) -> AssistantReview {
        let parts = sentences(answer)
        guard !parts.isEmpty, parts.allSatisfy({ sentenceOK($0, context: context) }) else {
            return AssistantReview(accepted: false, shown: rejection)
        }
        return AssistantReview(accepted: true, shown: answer)
    }

    private static func sentenceOK(_ sentence: String, context: AssistantContext) -> Bool {
        let trimmed = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix(unknownPrefix) {
            return trimmed.range(of: #"\d"#, options: .regularExpression) == nil
        }
        let cited = citationIDs(in: trimmed).filter { id in
            context.finding(id) != nil || context.availableReading(id) != nil
        }
        guard !cited.isEmpty else { return false }
        let source = cited.map { id -> String in
            if let finding = context.finding(id) {
                return "\(finding.sentence) \(finding.rule)"
            }
            return context.availableReading(id)?.citeableText ?? ""
        }.joined(separator: " ")
        let sourceNumbers = numbers(in: source)
        return numbers(in: withoutCitations(trimmed)).allSatisfy { sourceNumbers.contains($0) }
    }

    private static func citationIDs(in sentence: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"\[([A-Za-z0-9:_-]+)\]"#) else { return [] }
        let range = NSRange(sentence.startIndex..<sentence.endIndex, in: sentence)
        return regex.matches(in: sentence, range: range).compactMap { match in
            guard let r = Range(match.range(at: 1), in: sentence) else { return nil }
            return String(sentence[r])
        }
    }

    private static func withoutCitations(_ sentence: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"\[[A-Za-z0-9:_-]+\]"#) else { return sentence }
        let range = NSRange(sentence.startIndex..<sentence.endIndex, in: sentence)
        return regex.stringByReplacingMatches(in: sentence, range: range, withTemplate: "")
    }

    private static func numbers(in text: String) -> [String] {
        let folded = text.replacingOccurrences(of: #"(?<=\d),(?=\d)"#, with: "", options: .regularExpression)
        guard let regex = try? NSRegularExpression(pattern: #"\d+(?:\.\d+)?"#) else { return [] }
        let range = NSRange(folded.startIndex..<folded.endIndex, in: folded)
        return regex.matches(in: folded, range: range).compactMap { match in
            guard let r = Range(match.range, in: folded) else { return nil }
            return String(folded[r])
        }
    }

    /// Splits on a sentence end, not on a decimal point.
    private static func sentences(_ text: String) -> [String] {
        let chars = Array(text)
        var out: [String] = []
        var start = 0
        var index = 0
        while index < chars.count {
            let ch = chars[index]
            let boundary: Bool
            if ch == "\n" || ch == "!" || ch == "?" {
                boundary = true
            } else if ch == "." {
                let next = index + 1 < chars.count ? chars[index + 1] : " "
                boundary = next == " " || next == "\n" || index + 1 == chars.count
            } else {
                boundary = false
            }
            if boundary {
                let slice = String(chars[start...index]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !slice.isEmpty { out.append(slice) }
                start = index + 1
            }
            index += 1
        }
        if start < chars.count {
            let slice = String(chars[start...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !slice.isEmpty { out.append(slice) }
        }
        return out
    }
}

/// Answers only by quoting a finding or an available reading, or by saying it
/// cannot know. It does not call a model and it does not invent a number.
public struct GroundedProvider: AssistantProvider {
    public init() {}

    public func answer(question: String, context: AssistantContext) -> String {
        let asked = tokens(question)
        let finding = context.findings
            .map { ($0, overlap(asked, tokens($0.sentence))) }
            .filter { $0.1 > 0 }
            .max { $0.1 < $1.1 }
        let reading = context.readings
            .map { ($0, overlap(asked, tokens($0.name))) }
            .filter { $0.1 > 0 }
            .max { $0.1 < $1.1 }
        if let finding, finding.1 >= (reading?.1 ?? 0) {
            return cited(finding.0.sentence, id: finding.0.id)
        }
        if let reading {
            if reading.0.isAvailable, let text = reading.0.text {
                return cited("\(reading.0.name) reads \(text)", id: reading.0.id)
            }
            let reason = reading.0.unavailableReason ?? "that reading has no value"
            return "\(CitationGate.unknownPrefix) \(reason)."
        }
        return "\(CitationGate.unknownPrefix) I have no finding or reading for that."
    }

    private func cited(_ sentence: String, id: String) -> String {
        var body = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        if body.hasSuffix(".") { body.removeLast() }
        return "\(body) [\(id)]."
    }

    private func overlap(_ asked: Set<String>, _ source: Set<String>) -> Int {
        asked.intersection(source).count
    }

    private func tokens(_ text: String) -> Set<String> {
        let stop: Set<String> = [
            "from", "usual", "risen", "fallen", "warm", "idle", "this", "that", "have", "with",
            "more", "than", "left", "their", "ranges", "range", "within", "trips", "each", "other",
            "above", "below", "been", "long", "term", "still", "about", "what", "when", "where",
            "your", "does", "will", "just", "said", "tell", "finding", "read", "back", "into",
            "over", "under", "state", "notice", "changed",
        ]
        let parts = text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted)
        return Set(parts.filter { $0.count >= 4 && !stop.contains($0) })
    }
}
