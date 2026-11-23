import Charts
import MayaKit
import MayaUI
import SwiftUI

/// The CAN Monitor (PRD §6.11): raw frames, a per-ID aggregate, and which bytes move.
/// Everything here is counted and timed from received frames. Nothing is decoded.
struct LiveDataView: View {
    enum Mode: String, CaseIterable, Hashable {
        case frames = "Frames"
        case byId = "By ID"
        case bytes = "Byte changes"
    }

    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @State private var mode: Mode = .frames

    private var filteredFrames: [FrameRow] {
        let query = model.liveDataFilterQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return model.frames.filter { frame in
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
        let frames = filteredFrames
        VStack(alignment: .leading, spacing: MayaSpace.s16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: MayaSpace.s4) {
                    Text("CAN monitor")
                        .font(MayaType.title)
                        .foregroundStyle(palette.text)
                    Text("Received frames, counted and timed. Payloads are shown raw, not decoded.")
                        .font(MayaType.body)
                        .foregroundStyle(palette.muted)
                }
                Spacer()
                if !model.frames.isEmpty {
                    Text("\(frames.count) of \(model.frames.count) frames")
                        .font(MayaType.caption)
                        .monospacedDigit()
                        .foregroundStyle(palette.faint)
                }
                Button {
                    model.isStreamPaused.toggle()
                } label: {
                    Label(model.isStreamPaused ? "Resume" : "Pause", systemImage: model.isStreamPaused ? "play.fill" : "pause.fill")
                }
                .buttonStyle(QuietButtonStyle())
                .accessibilityLabel(model.isStreamPaused ? "Resume frame stream" : "Pause frame stream")
            }
            HStack(spacing: MayaSpace.s12) {
                SegmentedPill(Mode.allCases, selection: $mode) { $0.rawValue }
                    .frame(width: 320)
                Spacer()
                HStack(spacing: MayaSpace.s8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.faint)
                    TextField("Filter by ID or payload", text: $model.liveDataFilterQuery)
                        .textFieldStyle(.plain)
                        .font(MayaType.body)
                        .foregroundStyle(palette.text)
                        .accessibilityLabel("Filter frames by arbitration ID or hex payload")
                    if !model.liveDataFilterQuery.isEmpty {
                        Button {
                            model.liveDataFilterQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(palette.faint)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear filter")
                    }
                }
                .padding(.horizontal, MayaSpace.s12)
                .frame(width: 260, height: 28)
                .mayaControlChrome()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Direction in the recording")
                        .font(MayaType.legend)
                        .foregroundStyle(palette.faint)
                    SegmentedPill(RecordingDirection.options, selection: $model.liveDataDirectionFilter, title: RecordingDirection.label)
                        .frame(width: 292)
                        .help(RecordingDirection.help)
                        .accessibilityLabel("Direction in the recording")
                }
            }
            content(frames, palette)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, MayaSpace.s24)
        .padding(.top, MayaSpace.s20)
        .padding(.bottom, MayaSpace.s16)
    }

    @ViewBuilder
    private func content(_ frames: [FrameRow], _ palette: MayaPalette) -> some View {
        if model.frames.isEmpty {
            Card {
                EmptyState(reason: "No frames yet. Load a recording from the command palette.", actionTitle: "Load replay…") {
                    model.paletteQuery = "fixture"
                    model.palettePresented = true
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        } else if frames.isEmpty {
            Card { EmptyState(reason: "No frames match this filter.") }
                .frame(maxHeight: .infinity, alignment: .top)
        } else {
            switch mode {
            case .frames:
                FrameTable(frames: frames)
            case .byId:
                IdAggregateList(stats: CanIdAggregator.stats(frames))
            case .bytes:
                ByteHeatmap(stats: CanIdAggregator.stats(frames))
            }
        }
    }
}

// MARK: - Frames

private struct FrameTable: View {
    var frames: [FrameRow]
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let start = frames.lazy.map(\.timestampNs).min() ?? 0
        Table(frames) {
            TableColumn("Time") { row in
                Text(String(format: "+%.3f ms", Double(row.timestampNs - start) / 1_000_000))
                    .font(MayaType.code)
                    .foregroundStyle(palette.muted)
            }
            .width(min: 90, ideal: 110)
            TableColumn("ID") { row in
                Text(row.arbitrationId)
                    .font(MayaType.code)
                    .foregroundStyle(palette.text)
            }
            .width(min: 70, ideal: 90)
            TableColumn("DLC") { row in
                Text("\(row.dlc)")
                    .font(MayaType.code)
                    .foregroundStyle(palette.muted)
            }
            .width(min: 36, ideal: 44)
            TableColumn("Payload") { row in
                Text(formatHexPayload(row.dataHex))
                    .font(MayaType.code)
                    .foregroundStyle(palette.text)
            }
            .width(min: 180, ideal: 240)
            TableColumn("In recording") { row in
                Text(RecordingDirection.label(row.direction))
                    .font(MayaType.code)
                    .foregroundStyle(palette.faint)
                    .help(RecordingDirection.help)
            }
            .width(min: 88, ideal: 110)
        }
        .scrollContentBackground(.hidden)
        .background(palette.surface.opacity(0.6), in: RoundedRectangle(cornerRadius: MayaRadius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: MayaRadius.card, style: .continuous).strokeBorder(palette.hairline, lineWidth: 1))
    }
}

// MARK: - By ID

private struct IdAggregateList: View {
    var stats: [CanIdStats]
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        Card {
            VStack(spacing: 0) {
                header(palette)
                Rectangle().fill(palette.hairline).frame(height: 1)
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(stats) { stat in
                            IdRow(stat: stat)
                            Rectangle().fill(palette.hairline).frame(height: 1)
                        }
                    }
                }
            }
        }
    }

    private func header(_ palette: MayaPalette) -> some View {
        HStack(spacing: 0) {
            Text("ID").frame(width: 80, alignment: .leading)
            Text("Frames").frame(width: 64, alignment: .trailing)
            Text("Rate").frame(width: 88, alignment: .trailing)
            Text("Period").frame(width: 88, alignment: .trailing)
            Text("Jitter").frame(width: 80, alignment: .trailing)
            Text("Last payload").padding(.leading, MayaSpace.s24)
            Spacer()
        }
        .font(MayaType.caption)
        .foregroundStyle(palette.faint)
        .padding(.horizontal, MayaSpace.s16)
        .padding(.vertical, MayaSpace.s8)
    }
}

private struct IdRow: View {
    var stat: CanIdStats
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        HStack(spacing: 0) {
            Text(stat.id)
                .font(MayaType.code)
                .foregroundStyle(palette.text)
                .frame(width: 80, alignment: .leading)
            Text("\(stat.count)")
                .frame(width: 64, alignment: .trailing)
                .foregroundStyle(palette.text)
            Text(stat.rateHz.map { String(format: "%.1f Hz", $0) } ?? Reading.placeholder)
                .frame(width: 88, alignment: .trailing)
                .foregroundStyle(stat.rateHz == nil ? palette.faint : palette.text)
            Text(stat.periodMs.map { String(format: "%.2f ms", $0) } ?? Reading.placeholder)
                .frame(width: 88, alignment: .trailing)
                .foregroundStyle(stat.periodMs == nil ? palette.faint : palette.text)
            Text(stat.jitterMs.map { String(format: "%.2f ms", $0) } ?? Reading.placeholder)
                .frame(width: 80, alignment: .trailing)
                .foregroundStyle(stat.jitterMs == nil ? palette.faint : palette.text)
            HStack(spacing: 3) {
                ForEach(Array(stat.lastPayload.enumerated()), id: \.offset) { index, value in
                    ByteCell(value: value, changed: stat.changedInLast.contains(index))
                }
            }
            .padding(.leading, MayaSpace.s24)
            Spacer()
        }
        .font(MayaType.body)
        .monospacedDigit()
        .padding(.horizontal, MayaSpace.s16)
        .padding(.vertical, 7)
        .mayaHover(radius: 0)
        .help(stat.count < 2 ? "One frame: rate, period and jitter need at least two." : "")
        .accessibilityElement(children: .combine)
    }
}

/// One payload byte. It flashes gold for 400 ms when it differs from the previous frame.
private struct ByteCell: View {
    var value: UInt8
    var changed: Bool
    @State private var flash = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let palette = MayaPalette(colorScheme)
        Text(String(format: "%02X", value))
            .font(MayaType.code)
            .foregroundStyle(flash ? palette.lotus : (changed ? palette.text : palette.muted))
            .frame(width: 24, height: 20)
            .background(flash ? palette.lotusSoft : Color.clear, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            .onAppear { if changed { pulse() } }
            .onChange(of: value) { _, _ in if changed { pulse() } }
    }

    private func pulse() {
        flash = true
        withAnimation((reduceMotion ? MayaMotion.fade : MayaMotion.curve(0.4)).delay(0.05)) {
            flash = false
        }
    }
}

// MARK: - Byte changes

/// Which byte positions move, per ID: brighter cells changed more often between frames.
private struct ByteHeatmap: View {
    private struct Cell {
        let markId: String
        let id: String
        let byte: Int
        let changes: Int
    }

    var stats: [CanIdStats]
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        let cells = stats.flatMap { stat in
            stat.changeCounts.enumerated().map {
                Cell(markId: "\(stat.id):B\($0.offset)", id: stat.id, byte: $0.offset, changes: $0.element)
            }
        }
        let peak = max(cells.lazy.map(\.changes).max() ?? 0, 1)
        Card {
            VStack(alignment: .leading, spacing: MayaSpace.s12) {
                SectionHeader(
                    "Byte changes",
                    subtitle: peak == 1 && cells.allSatisfy({ $0.changes == 0 })
                        ? "No byte has changed yet. Each ID needs at least two frames."
                        : "How often each byte differs from the previous frame of the same ID.",
                    systemImage: "square.grid.3x3"
                )
                Chart(cells, id: \.markId) { cell in
                    RectangleMark(
                        x: .value("Byte", "B\(cell.byte)"),
                        y: .value("ID", cell.id)
                    )
                    .foregroundStyle(palette.text.opacity(0.06 + 0.94 * Double(cell.changes) / Double(peak)))
                    .cornerRadius(3)
                }
                .chartXAxis {
                    AxisMarks { _ in
                        AxisValueLabel().font(MayaType.code).foregroundStyle(palette.faint)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { _ in
                        AxisValueLabel().font(MayaType.code).foregroundStyle(palette.muted)
                    }
                }
                .frame(minHeight: CGFloat(max(stats.count, 4)) * 24)
            }
            .padding(MayaSpace.s16)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}
