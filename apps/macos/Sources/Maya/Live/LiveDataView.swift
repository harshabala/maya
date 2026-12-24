import Charts
import MayaKit
import MayaUI
import SwiftUI

/// Live (PRD §6.11, the CAN monitor): raw frames, a per-ID aggregate, and which bytes move.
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
    @FocusState private var filterFocused: Bool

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
        let frames = filteredFrames
        VStack(alignment: .leading, spacing: MayaSpace.s16) {
            PageHeader(item: .liveData, subtitle: "Received frames, counted and timed. Payloads are shown raw, not decoded.") {
                if !model.frames.isEmpty {
                    Text("\(frames.count) of \(model.frames.count) frames")
                        .font(MayaType.caption)
                        .monospacedDigit()
                        .foregroundStyle(palette.faint)
                        .fixedSize()
                }
                Button {
                    model.isStreamPaused.toggle()
                } label: {
                    IconLabel(model.isStreamPaused ? "Resume" : "Pause", icon: model.isStreamPaused ? .play : .pause)
                }
                .buttonStyle(QuietButtonStyle())
                .accessibilityLabel(model.isStreamPaused ? "Resume frame stream" : "Pause frame stream")
            }
            // One row when it fits; the filters drop under the view switch when it doesn't.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: MayaSpace.s12) {
                    modePicker
                    Spacer(minLength: MayaSpace.s12)
                    filterField(palette).frame(width: 232)
                    directionPicker
                }
                VStack(alignment: .leading, spacing: MayaSpace.s8) {
                    modePicker
                    HStack(spacing: MayaSpace.s12) {
                        filterField(palette)
                        directionPicker
                    }
                }
            }
            content(frames, palette)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .pageFrame()
    }

    private var modePicker: some View {
        SegmentedPill(Mode.allCases, selection: $mode) { $0.rawValue }
            .fixedSize()
            .accessibilityLabel("View")
    }

    private var directionPicker: some View {
        SegmentedPill(RecordingDirection.options, selection: Bindable(model).liveDataDirectionFilter, title: RecordingDirection.label)
            .fixedSize()
            .help(RecordingDirection.help)
            .accessibilityLabel("Direction in the recording")
    }

    private func filterField(_ palette: MayaPalette) -> some View {
        HStack(spacing: MayaSpace.s8) {
            Icon(.magnifyingGlass, size: 14)
                .foregroundStyle(palette.muted)
            TextField("Filter by ID or payload", text: Bindable(model).liveDataFilterQuery)
                .textFieldStyle(.plain)
                .font(MayaType.body)
                .foregroundStyle(palette.text)
                .focused($filterFocused)
                .accessibilityLabel("Filter frames by arbitration ID or hex payload")
            if !model.liveDataFilterQuery.isEmpty {
                Button {
                    model.liveDataFilterQuery = ""
                } label: {
                    Icon(.x, size: MayaIconSize.small)
                        .foregroundStyle(palette.muted)
                        .contentShape(Rectangle().inset(by: -6))
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel("Clear filter")
            }
        }
        .padding(.horizontal, MayaSpace.s8)
        .frame(height: 30)
        .mayaControlChrome(focused: filterFocused)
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
        FramePanel {
            FrameColumns(
                time: Text("Time"), id: Text("ID"), length: Text("Length"),
                payload: Text("Payload"), direction: Text("In recording")
            )
        } rows: {
            ForEach(frames) { row in
                FrameColumns(
                    time: Text(String(format: "+%.3f ms", Double(row.timestampNs - start) / 1_000_000)).foregroundStyle(palette.muted),
                    id: Text(row.arbitrationId).foregroundStyle(palette.text),
                    length: Text("\(row.dlc)").foregroundStyle(palette.muted),
                    payload: Text(formatHexPayload(row.dataHex)).foregroundStyle(palette.text),
                    direction: Text(RecordingDirection.label(row.direction)).foregroundStyle(palette.faint)
                )
                .font(MayaType.code)
                .frame(height: 26)
                .mayaRowHover()
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// One set of column widths for the head and every row.
private struct FrameColumns: View {
    var time: Text
    var id: Text
    var length: Text
    var payload: Text
    var direction: Text

    var body: some View {
        HStack(spacing: 0) {
            time.frame(width: 112, alignment: .leading)
            id.frame(width: 72, alignment: .leading)
            length.frame(width: 56, alignment: .leading)
            payload.frame(maxWidth: .infinity, alignment: .leading)
            direction.frame(width: 88, alignment: .leading)
        }
        .lineLimit(1)
        .padding(.horizontal, MayaSpace.s16)
    }
}

/// A panel with a fixed head and rows that scroll under it. Frames and By ID share it.
private struct FramePanel<Head: View, Rows: View>: View {
    @ViewBuilder var head: Head
    @ViewBuilder var rows: Rows
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Card {
            VStack(spacing: 0) {
                head
                    .font(MayaType.legend)
                    .foregroundStyle(MayaPalette(colorScheme).muted)
                    .frame(height: 32)
                Rule()
                ScrollView {
                    LazyVStack(spacing: 0) { rows }
                        .padding(.vertical, MayaSpace.s4)
                }
            }
        }
    }
}

// MARK: - By ID

private struct IdAggregateList: View {
    var stats: [CanIdStats]

    var body: some View {
        FramePanel {
            HStack(spacing: 0) {
                Text("ID").frame(width: 72, alignment: .leading)
                Text("Frames").frame(width: 56, alignment: .trailing)
                Text("Rate").frame(width: 80, alignment: .trailing)
                Text("Period").frame(width: 80, alignment: .trailing)
                Text("Jitter").frame(width: 72, alignment: .trailing)
                Text("Last payload").padding(.leading, MayaSpace.s24)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, MayaSpace.s16)
        } rows: {
            ForEach(stats) { IdRow(stat: $0) }
        }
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
                .frame(width: 72, alignment: .leading)
            Text("\(stat.count)")
                .frame(width: 56, alignment: .trailing)
                .foregroundStyle(palette.text)
            Text(stat.rateHz.map { String(format: "%.1f Hz", $0) } ?? Reading.placeholder)
                .frame(width: 80, alignment: .trailing)
                .foregroundStyle(stat.rateHz == nil ? palette.faint : palette.text)
            Text(stat.periodMs.map { String(format: "%.2f ms", $0) } ?? Reading.placeholder)
                .frame(width: 80, alignment: .trailing)
                .foregroundStyle(stat.periodMs == nil ? palette.faint : palette.text)
            Text(stat.jitterMs.map { String(format: "%.2f ms", $0) } ?? Reading.placeholder)
                .frame(width: 72, alignment: .trailing)
                .foregroundStyle(stat.jitterMs == nil ? palette.faint : palette.text)
            HStack(spacing: 0) {
                ForEach(Array(stat.lastPayload.enumerated()), id: \.offset) { index, value in
                    ByteCell(value: value, changed: stat.changedInLast.contains(index))
                }
            }
            .padding(.leading, MayaSpace.s24)
            Spacer(minLength: 0)
        }
        .font(MayaType.body)
        .monospacedDigit()
        .padding(.horizontal, MayaSpace.s16)
        .frame(height: 32)
        .mayaRowHover()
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
            .background(flash ? palette.lotusSoft : Color.clear, in: RoundedRectangle(cornerRadius: MayaSpace.s4, style: .continuous))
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
                        : "How often each byte differs from the previous frame of the same ID. Brighter means more often."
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
