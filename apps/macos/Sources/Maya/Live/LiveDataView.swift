import MayaKit
import MayaUI
import SwiftUI

struct LiveDataView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    private var filteredFrames: [FrameRow] {
        model.frames.filter { frame in
            let query = model.liveDataFilterQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let queryMatch = query.isEmpty ||
                frame.arbitrationId.lowercased().contains(query) ||
                frame.dataHex.lowercased().contains(query)
            let directionMatch = model.liveDataDirectionFilter == "ALL" ||
                frame.direction.uppercased() == model.liveDataDirectionFilter
            return queryMatch && directionMatch
        }
    }

    var body: some View {
        let palette = MayaPalette(colorScheme)
        @Bindable var model = model
        VStack(alignment: .leading, spacing: MayaSpace.s12) {
            HStack {
                Text("Live data")
                    .font(MayaType.headline)
                    .foregroundStyle(palette.text)
                Spacer()
                Button {
                    model.isStreamPaused.toggle()
                } label: {
                    Label(model.isStreamPaused ? "Resume" : "Pause", systemImage: model.isStreamPaused ? "play.fill" : "pause.fill")
                        .font(MayaType.caption)
                }
                .buttonStyle(QuietButtonStyle())
                .accessibilityLabel(model.isStreamPaused ? "Resume frame stream" : "Pause frame stream")
                if !model.frames.isEmpty {
                    Text("\(filteredFrames.count)/\(model.frames.count) buffered")
                        .font(MayaType.code)
                        .foregroundStyle(palette.muted)
                        .padding(.horizontal, MayaSpace.s8)
                        .padding(.vertical, 2)
                        .mayaBubble()
                }
            }
            HStack(spacing: MayaSpace.s12) {
                HStack(spacing: MayaSpace.s8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(palette.muted)
                    TextField("Filter by arbitration ID or hex", text: $model.liveDataFilterQuery)
                        .textFieldStyle(.plain)
                        .font(MayaType.code)
                        .foregroundStyle(palette.text)
                        .accessibilityLabel("Filter frames by arbitration ID or hex payload")
                    if !model.liveDataFilterQuery.isEmpty {
                        Button {
                            model.liveDataFilterQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(palette.muted)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, MayaSpace.s8)
                .padding(.vertical, MayaSpace.s4)
                .mayaControlChrome()
                SegmentedPill(["ALL", "RX", "TX"], selection: $model.liveDataDirectionFilter) { $0 }
            }
            if model.frames.isEmpty {
                Card {
                    EmptyState(reason: "No frames yet. Load a fixture from the command palette or from Replay Lab.")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filteredFrames.isEmpty {
                Card {
                    EmptyState(reason: "No frames match this filter.")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Table(filteredFrames) {
                    TableColumn("ID") { row in
                        Text(row.arbitrationId)
                            .font(MayaType.code)
                            .foregroundStyle(palette.text)
                    }
                    .width(min: 80, ideal: 100)
                    TableColumn("DLC") { row in
                        Text("\(row.dlc)")
                            .font(MayaType.code.monospacedDigit())
                            .foregroundStyle(palette.muted)
                    }
                    .width(min: 40, ideal: 50)
                    TableColumn("Data") { row in
                        Text(formatHexPayload(row.dataHex))
                            .font(MayaType.code)
                            .foregroundStyle(palette.text)
                    }
                    .width(min: 160, ideal: 220)
                    TableColumn("Dir") { row in
                        Text(row.direction.uppercased())
                            .font(MayaType.code)
                            .foregroundStyle(palette.text)
                    }
                    .width(min: 50, ideal: 60)
                }
            }
        }
        .padding(MayaSpace.s16)
        .background(palette.background)
    }
}
