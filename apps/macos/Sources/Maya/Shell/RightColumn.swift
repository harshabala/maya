import MayaKit
import MayaUI
import SwiftUI

struct RightColumn: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        VStack(spacing: 0) {
            Picker("Column", selection: Bindable(model).rightColumnMode) {
                Text("Inspector").tag(RightColumnMode.inspector)
                Text("Ask Maya").tag(RightColumnMode.ask)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(MayaSpace.s12)
            .accessibilityLabel("Right column mode")
            Rectangle().fill(palette.hairline).frame(height: 1)
            switch model.rightColumnMode {
            case .inspector:
                InspectorPanel()
            case .ask:
                AskColumn()
            }
        }
        .background(palette.surface)
        .overlay(alignment: .leading) {
            Rectangle().fill(palette.hairline).frame(width: 1)
        }
    }
}

struct InspectorPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        ScrollView {
            if let inspected = model.inspected {
                VStack(alignment: .leading, spacing: MayaSpace.s16) {
                    ValueView(reading: inspected.reading, label: inspected.label)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    StateChip(inspected.reading.state)
                    meta("Provenance", inspected.reading.provenance.title, palette)
                    meta("State", inspected.reading.state.title, palette)
                    meta("Unit", inspected.reading.unit ?? "None", palette)
                    meta("Observed", observed(inspected.reading), palette)
                    meta("Source", source(inspected.reading), palette)
                    if let reason = inspected.reading.unavailableReason {
                        meta("Reason", reason, palette)
                    }
                }
                .padding(MayaSpace.s16)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                EmptyState(reason: "Select a value to see where it came from. Nothing is selected.")
            }
        }
    }

    private func meta(_ label: String, _ value: String, _ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: MayaSpace.s4) {
            Text(label)
                .font(MayaType.caption)
                .foregroundStyle(palette.faint)
            Text(value)
                .font(MayaType.body)
                .foregroundStyle(palette.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func observed(_ reading: Reading) -> String {
        guard let suffix = RecordedAge.suffix(from: reading.observedAt) else {
            return "No observation time"
        }
        return suffix
    }

    private func source(_ reading: Reading) -> String {
        let summary = reading.source?.summary ?? ""
        return summary.isEmpty ? "No source recorded" : summary
    }
}

private extension Provenance {
    var title: String {
        switch self {
        case .live: return "Live"
        case .recorded: return "Recorded"
        case .learned: return "Learned"
        case .reference: return "Reference"
        case .unavailable: return "Unavailable"
        }
    }
}

private extension ReadingState {
    var title: String {
        switch self {
        case .ok: return "Ok"
        case .watch: return "Watch"
        case .outOfRange: return "Out of range"
        case .fault: return "Fault"
        case .inactive: return "Inactive"
        case .unknown: return "Unknown"
        }
    }
}

struct AskColumn: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        @Bindable var model = model
        VStack(spacing: 0) {
            HStack {
                Text("Ask Maya")
                    .font(MayaType.headline)
                    .foregroundStyle(palette.text)
                Spacer()
                Text("Read only")
                    .font(MayaType.caption)
                    .foregroundStyle(palette.faint)
                    .padding(.horizontal, MayaSpace.s8)
                    .padding(.vertical, 2)
                    .mayaBubble()
            }
            .padding(MayaSpace.s16)
            ScrollView {
                VStack(alignment: .leading, spacing: MayaSpace.s12) {
                    ForEach(model.copilotMessages) { message in
                        if message.sender == "user" {
                            HStack {
                                Spacer()
                                Text(message.text)
                                    .font(MayaType.body)
                                    .foregroundStyle(palette.text)
                                    .padding(MayaSpace.s12)
                                    .mayaBubble()
                            }
                        } else {
                            VStack(alignment: .leading, spacing: MayaSpace.s4) {
                                HStack {
                                    Text("Maya")
                                        .font(MayaType.caption)
                                        .foregroundStyle(palette.lotus)
                                    Spacer()
                                    Text(message.timestamp)
                                        .font(MayaType.caption)
                                        .foregroundStyle(palette.faint)
                                }
                                Text(message.text)
                                    .font(MayaType.body)
                                    .foregroundStyle(palette.text)
                            }
                            .padding(MayaSpace.s12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .mayaBubble(filled: false)
                        }
                    }
                }
                .padding(MayaSpace.s12)
            }
            Rectangle().fill(palette.hairline).frame(height: 1)
            HStack(spacing: MayaSpace.s8) {
                TextField("Ask Maya", text: $model.copilotInputText)
                    .textFieldStyle(.plain)
                    .font(MayaType.body)
                    .foregroundStyle(palette.text)
                    .accessibilityLabel("Ask Maya")
                    .onSubmit { model.showAsk(query: model.copilotInputText) }
                Button("Ask") { model.showAsk(query: model.copilotInputText) }
                    .buttonStyle(LotusButtonStyle())
                    .disabled(model.copilotInputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(MayaSpace.s12)
        }
    }
}
