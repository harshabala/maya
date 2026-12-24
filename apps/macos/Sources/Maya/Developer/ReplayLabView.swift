import MayaKit
import MayaUI
import SwiftUI

struct ReplayLabView: View {
    private struct Fixture: Identifiable {
        var path: String
        var id: String { path }
        var name: String { URL(fileURLWithPath: path).lastPathComponent }
    }

    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        @Bindable var model = model
        Page(item: .replay, subtitle: "Recordings Maya can listen to, and the sessions it has stored.") {
            SegmentedPill([0.5, 1.0, 2.0], selection: $model.replayRate) { rate in
                String(format: "%.1fx", rate)
            }
            .fixedSize()
            .accessibilityLabel("Replay speed")
        } content: {
            QuietSection("Recordings") {
                if model.fixtures.isEmpty {
                    empty("No recordings found. Add CAN log files (.jsonl) to the fixtures folder to replay them.", palette)
                } else {
                    RuledRows(model.fixtures.map(Fixture.init)) { fixture in
                        HStack {
                            Text(fixture.name)
                                .font(MayaType.code)
                                .foregroundStyle(palette.text)
                            Spacer()
                            Button("Load") {
                                Task { await model.loadFixture(fixture.path) }
                            }
                            .buttonStyle(QuietButtonStyle())
                            .disabled(model.busy)
                            .accessibilityLabel("Load \(fixture.name)")
                        }
                        .padding(.vertical, MayaSpace.s8)
                    }
                }
            }
            QuietSection("Stored sessions") {
                if model.sessions.isEmpty {
                    empty("No sessions stored yet.", palette)
                } else {
                    RuledRows(model.sessions) { session in
                        HStack {
                            Text(session.startedAt)
                                .font(MayaType.code)
                                .foregroundStyle(palette.text)
                            Spacer()
                            Text("\(session.sourceKind), \(session.frameCount) frames, received only")
                                .font(MayaType.caption)
                                .foregroundStyle(palette.muted)
                        }
                        .padding(.vertical, MayaSpace.s12)
                    }
                }
            }
        }
    }

    private func empty(_ reason: String, _ palette: MayaPalette) -> some View {
        Text(reason)
            .font(MayaType.body)
            .foregroundStyle(palette.muted)
    }
}
