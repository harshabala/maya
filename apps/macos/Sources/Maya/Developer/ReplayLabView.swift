import MayaKit
import MayaUI
import SwiftUI

struct ReplayLabView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        @Bindable var model = model
        VStack(alignment: .leading, spacing: MayaSpace.s16) {
            HStack {
                Text("Replay lab")
                    .font(MayaType.headline)
                    .foregroundStyle(palette.text)
                Spacer()
                SegmentedPill([0.5, 1.0, 2.0], selection: $model.replayRate) { rate in
                    String(format: "%.1fx", rate)
                }
            }
            Card {
                VStack(alignment: .leading, spacing: MayaSpace.s4) {
                    SectionHeader("Fixtures")
                        .padding(.horizontal, MayaSpace.s12)
                        .padding(.top, MayaSpace.s12)
                    if model.fixtures.isEmpty {
                        EmptyState(reason: "No fixtures found. Add CAN log files (.jsonl) to the fixtures directory to replay them.")
                    } else {
                        ForEach(model.fixtures, id: \.self) { path in
                            let name = URL(fileURLWithPath: path).lastPathComponent
                            HStack {
                                Text(name)
                                    .font(MayaType.code)
                                    .foregroundStyle(palette.text)
                                Spacer()
                                Button("Load") {
                                    Task { await model.loadFixture(path) }
                                }
                                .buttonStyle(QuietButtonStyle())
                                .disabled(model.busy)
                                .accessibilityLabel("Load \(name) fixture")
                            }
                            .padding(.horizontal, MayaSpace.s12)
                            .padding(.vertical, MayaSpace.s8)
                            if path != model.fixtures.last {
                                Rectangle().fill(palette.hairline).frame(height: 1)
                            }
                        }
                    }
                }
                .padding(.bottom, MayaSpace.s8)
            }
            Card {
                VStack(alignment: .leading, spacing: MayaSpace.s4) {
                    SectionHeader("Recorded sessions")
                        .padding(.horizontal, MayaSpace.s12)
                        .padding(.top, MayaSpace.s12)
                    if model.sessions.isEmpty {
                        EmptyState(reason: "No sessions recorded yet.")
                    } else {
                        ForEach(model.sessions) { session in
                            HStack {
                                Text(session.startedAt)
                                    .font(MayaType.code)
                                    .foregroundStyle(palette.text)
                                Spacer()
                                Text("\(session.sourceKind) · \(session.frameCount) frames · RX only")
                                    .font(MayaType.caption)
                                    .foregroundStyle(palette.muted)
                            }
                            .padding(.horizontal, MayaSpace.s12)
                            .padding(.vertical, MayaSpace.s8)
                            if session.id != model.sessions.last?.id {
                                Rectangle().fill(palette.hairline).frame(height: 1)
                            }
                        }
                    }
                }
                .padding(.bottom, MayaSpace.s8)
            }
            Spacer()
        }
        .padding(MayaSpace.s16)
        .background(palette.background)
    }
}
