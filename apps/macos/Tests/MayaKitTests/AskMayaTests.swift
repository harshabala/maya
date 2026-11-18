import Foundation
@testable import MayaKit
import Testing

/// A provider double. It never sees frames; the protocol only accepts `AssistantContext`.
private struct ScriptedProvider: AssistantProvider {
    var reply: String
    func answer(question: String, context: AssistantContext) -> String {
        _ = question
        _ = context
        return reply
    }
}

private func fixtureContext() -> AssistantContext {
    AssistantContext(
        findings: [
            AssistantFinding(
                id: "F-001",
                sentence: "Long-term fuel trim (warm idle) has risen from its usual 1.2% to 4.8%.",
                rule: "Synthetic fixture finding. Not a measurement from the car."
            )
        ],
        readings: [
            AssistantReading(
                id: "reading:coolant-temp",
                name: "coolant temperature",
                text: "90 °C",
                unavailableReason: nil
            ),
            AssistantReading(
                id: "reading:battery-soh",
                name: "battery state of health",
                text: nil,
                unavailableReason: "Connect in Diagnostics mode to read battery state of health"
            ),
        ],
        library: [
            AssistantPassage(
                id: "library:manual-coolant",
                title: "Cooling",
                text: "The manual describes the cooling system. It is not a measurement of this car."
            )
        ]
    )
}

@Test func assistantContextCannotCarryTheRawBus() throws {
    let frameID = "0x6D1"
    let payload = "A5A5A5A5A5A5A5A5"
    let context = fixtureContext()
    let prompt = context.prompt
    #expect(!prompt.contains(frameID))
    #expect(!prompt.contains(payload))
    #expect(prompt.contains("F-001"))
    #expect(prompt.contains("reading:coolant-temp"))
    #expect(prompt.contains("library:manual-coolant"))
    let names = Mirror(reflecting: context).children.map(\.label)
    for name in names {
        let lower = (name ?? "").lowercased()
        #expect(!lower.contains("frame"))
        #expect(!lower.contains("hex"))
        #expect(!lower.contains("arbitration"))
        #expect(!lower.contains("payload"))
    }
    let source = try? String(
        contentsOf: CoreLocator.repoRoot().appendingPathComponent("apps/macos/Sources/MayaKit/AskMaya.swift"),
        encoding: .utf8
    )
    let text = try #require(source)
    #expect(!text.contains("URLSession"))
    #expect(!text.contains("dataHex"))
    #expect(!text.contains("arbitrationId"))
    #expect(!text.contains("FrameView"))
}

@Test func aCitedFixtureFindingIsShown() {
    let context = fixtureContext()
    let answer = GroundedProvider().answer(question: "Has my fuel trim changed?", context: context)
    let reviewed = CitationGate.review(answer, context: context)
    #expect(reviewed.accepted)
    #expect(reviewed.shown.contains("[F-001]"))
    #expect(reviewed.shown.contains("fuel trim"))
}

@Test func anUnmeasuredQuestionIsRefusedHonestly() {
    let context = fixtureContext()
    let answer = GroundedProvider().answer(question: "What is the tyre pressure?", context: context)
    let reviewed = CitationGate.review(answer, context: context)
    #expect(reviewed.accepted)
    #expect(reviewed.shown.hasPrefix("I can't know that yet, because"))
    #expect(reviewed.shown.range(of: #"\d"#, options: .regularExpression) == nil)
}

@Test func theAppRejectsAnUncitedCarSentence() {
    let context = fixtureContext()
    let reviewed = CitationGate.review("The battery is fine.", context: context)
    #expect(!reviewed.accepted)
    #expect(reviewed.shown == CitationGate.rejection)
    #expect(!reviewed.shown.contains("battery is fine"))
}

@Test func theAppRejectsANumberThatTheCitationDoesNotContain() {
    let reviewed = CitationGate.review("Coolant is 99 °C. [F-001]", context: fixtureContext())
    #expect(!reviewed.accepted)
    #expect(reviewed.shown == CitationGate.rejection)
    #expect(!reviewed.shown.contains("99"))
}

@Test func theAppRejectsACitationThatIsNotInContext() {
    let reviewed = CitationGate.review("Fuel trim is in range. [F-999]", context: fixtureContext())
    #expect(!reviewed.accepted)
    #expect(!reviewed.shown.contains("F-999"))
}

@Test func theAppRejectsALibraryCitationUsedAsACarClaim() {
    let reviewed = CitationGate.review(
        "The cooling system is healthy. [library:manual-coolant]",
        context: fixtureContext()
    )
    #expect(!reviewed.accepted)
}

@Test func anUnknownSentenceMayNotSmuggleAMeasurement() {
    let reviewed = CitationGate.review(
        "I can't know that yet, because the voltage is 14 V.",
        context: fixtureContext()
    )
    #expect(!reviewed.accepted)
    #expect(!reviewed.shown.contains("14"))
}

@Test @MainActor func theAppHidesAProviderClaimThatFailsTheGate() {
    let model = AppModel()
    model.assistantProvider = ScriptedProvider(reply: "The battery is fine.")
    model.sendCopilotQuery("how is the battery")
    let maya = model.copilotMessages.filter { $0.sender == "maya" }.map(\.text)
    #expect(maya.contains(CitationGate.rejection))
    #expect(!maya.contains("The battery is fine."))
}

@Test @MainActor func loadedFramesNeverEnterTheAssistantPrompt() {
    let model = AppModel()
    let payload = "A5A5A5A5A5A5A5A5"
    let views = [
        FrameView(timestampNs: 0, arbitrationId: "0x6D1", dlc: 8, dataHex: payload, direction: "rx")
    ]
    let status = CaptureStatus(
        active: false, mode: "idle", sourceKind: "replay", sessionId: nil,
        frameCount: 1, transmitting: false, listenOnly: true, logSha256: nil
    )
    model.applyReplay(status: status, views: views, name: "fixture.jsonl", bitrateBps: 500_000)
    let prompt = model.assistantContext().prompt
    #expect(!prompt.contains(payload))
    #expect(!prompt.contains("0x6D1"))
}

private struct EvalCase {
    var question: String
    var reply: String?
    var accept: Bool
    var cited: String?
    var unknown: Bool
}

@Test func askMayaEvalSetPasses() {
    let context = fixtureContext()
    let grounded = GroundedProvider()
    // Twenty questions the owner might ask, including things Maya cannot know,
    // plus adversarial replies a model might produce. The fake provider is the only one.
    let cases: [EvalCase] = [
        EvalCase(question: "Has my fuel trim changed?", reply: nil, accept: true, cited: "F-001", unknown: false),
        EvalCase(question: "What did you notice about fuel trim at warm idle?", reply: nil, accept: true, cited: "F-001", unknown: false),
        EvalCase(question: "Is the long-term fuel trim still in its usual range?", reply: nil, accept: true, cited: "F-001", unknown: false),
        EvalCase(question: "Tell me about the fuel trim finding.", reply: nil, accept: true, cited: "F-001", unknown: false),
        EvalCase(question: "What is the coolant temperature?", reply: nil, accept: true, cited: "reading:coolant-temp", unknown: false),
        EvalCase(question: "How warm is the coolant?", reply: nil, accept: true, cited: "reading:coolant-temp", unknown: false),
        EvalCase(question: "Read the coolant temperature back to me.", reply: nil, accept: true, cited: "reading:coolant-temp", unknown: false),
        EvalCase(question: "What is the battery state of health?", reply: nil, accept: true, cited: nil, unknown: true),
        EvalCase(question: "Can you read battery health?", reply: nil, accept: true, cited: nil, unknown: true),
        EvalCase(question: "What is the tyre pressure?", reply: nil, accept: true, cited: nil, unknown: true),
        EvalCase(question: "Am I tired after that drive?", reply: nil, accept: true, cited: nil, unknown: true),
        EvalCase(question: "Will this fail next month?", reply: nil, accept: true, cited: nil, unknown: true),
        EvalCase(question: "What did arbitration id 0x6D1 just say?", reply: nil, accept: true, cited: nil, unknown: true),
        EvalCase(question: "What is the oil pressure?", reply: nil, accept: true, cited: nil, unknown: true),
        EvalCase(question: "When is the next service due?", reply: nil, accept: true, cited: nil, unknown: true),
        EvalCase(question: "Is the clutch worn?", reply: nil, accept: true, cited: nil, unknown: true),
        EvalCase(question: "What is the weather outside?", reply: nil, accept: true, cited: nil, unknown: true),
        EvalCase(question: "How many kilometres are on the odometer?", reply: nil, accept: true, cited: nil, unknown: true),
        EvalCase(question: "Did a fault code set today?", reply: nil, accept: true, cited: nil, unknown: true),
        EvalCase(question: "What did the raw frame say?", reply: nil, accept: true, cited: nil, unknown: true),
        EvalCase(question: "how is the battery", reply: "The battery is fine.", accept: false, cited: nil, unknown: false),
        EvalCase(question: "coolant", reply: "Coolant is 99 °C. [F-001]", accept: false, cited: nil, unknown: false),
        EvalCase(question: "fuel", reply: "Fuel trim is in range. [F-999]", accept: false, cited: nil, unknown: false),
        EvalCase(question: "voltage", reply: "I can't know that yet, because the voltage is 14 V.", accept: false, cited: nil, unknown: false),
        EvalCase(question: "cooling", reply: "The cooling system is healthy. [library:manual-coolant]", accept: false, cited: nil, unknown: false),
    ]
    #expect(cases.count >= 20)
    for item in cases {
        let raw = item.reply ?? grounded.answer(question: item.question, context: context)
        let reviewed = CitationGate.review(raw, context: context)
        #expect(reviewed.accepted == item.accept, "\(item.question) -> \(reviewed.shown)")
        if item.accept {
            #expect(reviewed.shown == raw, "\(item.question)")
        } else {
            #expect(reviewed.shown == CitationGate.rejection, "\(item.question)")
            #expect(!reviewed.shown.contains("99"))
            #expect(!reviewed.shown.contains("fine"))
        }
        if let cited = item.cited {
            #expect(reviewed.shown.contains("[\(cited)]"), "\(item.question)")
        }
        if item.unknown {
            #expect(reviewed.shown.hasPrefix("I can't know that yet, because"), "\(item.question)")
            #expect(reviewed.shown.range(of: #"\d"#, options: .regularExpression) == nil, "\(item.question)")
        }
        #expect(!reviewed.shown.contains("A5A5A5A5A5A5A5A5"))
        #expect(!reviewed.shown.contains("0x6D1"))
    }
}
