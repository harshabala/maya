import MayaKit
import MayaUI
import SwiftUI

struct RightColumn: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(spacing: 0) {
            SegmentedPill([RightColumnMode.inspector, .ask], selection: Bindable(model).rightColumnMode) { mode in
                mode == .inspector ? "Inspector" : "Ask Maya"
            }
            .padding(.horizontal, MayaSpace.s12)
            .padding(.vertical, MayaSpace.s8)
            .accessibilityLabel("Right column mode")
            Rectangle().fill(palette.hairline).frame(height: 1)
            Group {
                switch model.rightColumnMode {
                case .inspector:
                    InspectorPanel()
                case .ask:
                    AskColumn()
                }
            }
            .transition(.opacity)
        }
        // Clicking a value switches to the Inspector; that change cross-fades too.
        .animation(MayaMotion.fade, value: model.rightColumnMode)
        .background(palette.chrome)
    }
}

// MARK: - Inspector

struct InspectorPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = MayaPalette(colorScheme)
        ScrollView {
            if let inspected = model.inspected {
                let reading = model.reading(for: inspected.key)
                VStack(alignment: .leading, spacing: MayaSpace.s24) {
                    VStack(alignment: .leading, spacing: MayaSpace.s12) {
                        ValueView(reading: reading, label: inspected.label, scale: .hero, key: inspected.key, showsReason: false)
                        if reading.state != .unknown {
                            StateChip(reading.state)
                        }
                    }
                    if let reason = reading.unavailableReason {
                        Text(reason)
                            .font(MayaType.body)
                            .foregroundStyle(palette.muted)
                            .padding(MayaSpace.s12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(palette.surface, in: RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous).strokeBorder(palette.hairline, lineWidth: 1))
                    }
                    VStack(alignment: .leading, spacing: MayaSpace.s12) {
                        Text("Where this comes from")
                            .font(MayaType.caption)
                            .foregroundStyle(palette.faint)
                        SourceChain(steps: chain(for: reading))
                    }
                    Button {
                        model.showAsk(query: "Tell me about \(inspected.label.lowercased())")
                    } label: {
                        HStack(spacing: MayaSpace.s8) {
                            LotusGlyph(size: 12)
                            Text("Ask Maya about this")
                        }
                    }
                    .buttonStyle(LotusButtonStyle())
                }
                .padding(MayaSpace.s16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(inspected.label)
                .transition(MayaMotion.rise(reduceMotion))
            } else {
                VStack(alignment: .leading, spacing: MayaSpace.s12) {
                    Image(systemName: "scope")
                        .font(.system(size: 20, weight: .light))
                        .foregroundStyle(palette.faint)
                    Text("Select any value")
                        .font(MayaType.headline)
                        .foregroundStyle(palette.text)
                    Text("Click a number anywhere in Maya to see where it came from, how it was computed, and what is missing.")
                        .font(MayaType.body)
                        .foregroundStyle(palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(MayaSpace.s24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .animation(MayaMotion.choose(MayaMotion.screen, reduceMotion: reduceMotion), value: model.inspected?.label)
    }

    /// Origin, then computation, then the reading itself. Each step is a fact the model holds.
    private func chain(for reading: Reading) -> [SourceChain.Step] {
        var steps: [SourceChain.Step] = []
        switch reading.provenance {
        case .recorded:
            steps.append(.init(title: "Recorded frames", detail: "Stored session"))
        case .replay:
            steps.append(.init(title: "Replay file", detail: "\(model.loadedFixtureName ?? "A recording"), not captured from this car"))
        case .live:
            steps.append(.init(title: "Live bus", detail: "Received moments ago"))
        case .reference:
            steps.append(.init(title: "Vehicle profile", detail: "Stored reference data"))
        case .learned:
            steps.append(.init(title: "Your history", detail: "Learned by Maya"))
        case .unavailable:
            steps.append(.init(title: "No source", detail: "Nothing trustworthy to read yet", isMissing: true))
        }
        if let source = reading.source?.summary, !source.isEmpty {
            steps.append(.init(title: "Computed", detail: source, isCode: true))
        }
        if let age = RecordedAge.suffix(from: reading.observedAt) {
            steps.append(.init(title: "Observed", detail: age))
        }
        steps.append(.init(
            title: reading.isAvailable ? "Shown here" : "Shown as",
            detail: reading.isAvailable ? reading.displayText : Reading.placeholder,
            isMissing: !reading.isAvailable
        ))
        return steps
    }
}

/// A vertical chain of provenance steps joined by a hairline, ending at the value.
struct SourceChain: View {
    struct Step: Identifiable {
        var title: String
        var detail: String
        var isCode: Bool = false
        var isMissing: Bool = false
        var id: String { title + detail }
    }

    var steps: [Step]
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                let last = index == steps.count - 1
                HStack(alignment: .top, spacing: MayaSpace.s12) {
                    VStack(spacing: 0) {
                        Circle()
                            .strokeBorder(step.isMissing ? palette.faint : (last ? palette.lotus : palette.muted), lineWidth: 1.5)
                            .background(Circle().fill(last && !step.isMissing ? palette.lotus.opacity(0.25) : .clear))
                            .frame(width: 9, height: 9)
                            .padding(.top, 4)
                        if !last {
                            Rectangle()
                                .fill(palette.hairlineStrong)
                                .frame(width: 1)
                                .frame(maxHeight: .infinity)
                        }
                    }
                    .frame(width: 9)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(step.title)
                            .font(MayaType.caption)
                            .foregroundStyle(palette.faint)
                        Text(step.detail)
                            .font(step.isCode ? MayaType.code : MayaType.body)
                            .foregroundStyle(step.isMissing ? palette.muted : palette.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.bottom, last ? 0 : MayaSpace.s16)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// MARK: - Ask Maya

struct AskColumn: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool

    var body: some View {
        let palette = MayaPalette(colorScheme)
        @Bindable var model = model
        VStack(spacing: 0) {
            presence(palette)
            Rectangle().fill(palette.hairline).frame(height: 1)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: MayaSpace.s20) {
                        ForEach(model.copilotMessages) { message in
                            if message.sender == "user" {
                                userMessage(message, palette)
                            } else {
                                mayaMessage(message, palette)
                            }
                        }
                    }
                    .padding(MayaSpace.s16)
                    // The model appends messages without animation; animating here makes
                    // each message's own transition actually play.
                    .animation(MayaMotion.choose(MayaMotion.screen, reduceMotion: reduceMotion), value: model.copilotMessages.count)
                }
                .onChange(of: model.copilotMessages.count) { _, _ in
                    if let last = model.copilotMessages.last {
                        withAnimation(MayaMotion.choose(MayaMotion.screen, reduceMotion: reduceMotion)) {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }
            composer(palette)
        }
    }

    private func presence(_ palette: MayaPalette) -> some View {
        HStack(spacing: MayaSpace.s12) {
            LotusGlyph(size: 22, mood: model.coreOffline ? .absent : .present)
                .frame(width: 32, height: 32)
                .background(palette.lotusSoft, in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text(model.nicknameReading.isAvailable ? model.nicknameReading.displayText : "Maya")
                    .font(MayaType.headline)
                    .foregroundStyle(palette.text)
                Text(model.coreOffline ? "Offline" : "Observing, read-only")
                    .font(MayaType.caption)
                    .foregroundStyle(palette.faint)
            }
            Spacer()
        }
        .padding(MayaSpace.s16)
        .accessibilityElement(children: .combine)
    }

    private func userMessage(_ message: CopilotMessage, _ palette: MayaPalette) -> some View {
        HStack {
            Spacer(minLength: MayaSpace.s32)
            Text(message.text)
                .font(MayaType.body)
                .foregroundStyle(palette.text)
                .padding(.horizontal, MayaSpace.s12)
                .padding(.vertical, MayaSpace.s8)
                .mayaBubble()
                .textSelection(.enabled)
        }
        .id(message.id)
        .transition(MayaMotion.rise(reduceMotion))
    }

    private func mayaMessage(_ message: CopilotMessage, _ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                LotusGlyph(size: 11)
                Text(model.nicknameReading.isAvailable ? model.nicknameReading.displayText : "Maya")
                    .font(MayaType.caption)
                    .foregroundStyle(palette.lotus)
            }
            // Maya speaks in its own voice (New York); your messages stay in the interface face.
            Text(message.text)
                .font(MayaType.voice(15))
                .lineSpacing(4)
                .foregroundStyle(palette.text)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .id(message.id)
        .transition(MayaMotion.rise(reduceMotion))
    }

    private func composer(_ palette: MayaPalette) -> some View {
        @Bindable var model = model
        let empty = model.copilotInputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        // Until an assistant is connected the composer says what it needs instead of
        // accepting a question it can only refuse.
        let canAsk = model.assistantConnected
        return HStack(alignment: .bottom, spacing: MayaSpace.s8) {
            TextField(canAsk ? "Ask Maya" : "Needs Claude and Gemini connected",
                      text: $model.copilotInputText, axis: .vertical)
                .textFieldStyle(.plain)
                .font(MayaType.body)
                .foregroundStyle(palette.text)
                .lineLimit(1...5)
                .focused($focused)
                .padding(.vertical, 6)
                .disabled(!canAsk)
                .accessibilityLabel("Ask Maya")
                .accessibilityHint(canAsk ? "" : "Unavailable until Claude and Gemini are connected")
                .onSubmit { send() }
            SendButton(enabled: canAsk && !empty) { send() }
        }
        .opacity(canAsk ? 1 : 0.6)
        .padding(.leading, MayaSpace.s12)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .background(palette.surface, in: RoundedRectangle(cornerRadius: MayaRadius.card, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: MayaRadius.card, style: .continuous)
                .strokeBorder(focused ? palette.lotus.opacity(0.55) : palette.hairlineStrong, lineWidth: 1)
        )
        .animation(MayaMotion.choose(MayaMotion.hover, reduceMotion: reduceMotion), value: focused)
        .padding(MayaSpace.s12)
    }

    private func send() {
        model.showAsk(query: model.copilotInputText)
    }
}
