import MayaKit
import MayaUI
import SwiftUI

/// The digital twin and the plain-language request flow. Everything here happens on the twin:
/// the car is never involved, and the page says so wherever a plan appears.
struct TwinView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var request = ""

    var body: some View {
        let palette = MayaPalette(colorScheme)
        ScrollView {
            VStack(alignment: .leading, spacing: MayaSpace.s20) {
                header(palette)
                requestField(palette)
                outcome(palette)
                if let state = model.twinState {
                    TwinStateSection(state: state)
                } else if model.twinError == nil {
                    SkeletonBlock(height: 160, radius: MayaRadius.card)
                }
                if let error = model.twinError {
                    Text(error).font(MayaType.caption).foregroundStyle(MayaPalette.fault)
                }
            }
            .padding(.horizontal, MayaSpace.s24)
            .padding(.vertical, MayaSpace.s20)
            .frame(maxWidth: 980, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .animation(MayaMotion.choose(MayaMotion.fade, reduceMotion: reduceMotion), value: model.planOutcome)
        .task(id: model.isConnected) {
            if model.isConnected { await model.refreshTwin() }
        }
    }

    private func header(_ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: MayaSpace.s8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Twin").font(MayaType.title).foregroundStyle(palette.text)
                Spacer(minLength: MayaSpace.s16)
                if let twin = model.twinState?.twin {
                    StatusCapsule(twin.placeholder ? TwinLabels.placeholder : "Read from the car", color: MayaPalette.watch)
                        .fixedSize()
                        .help("This twin was built from the vehicle profile. No value in it was read from the car.")
                }
            }
            Text("Ask for a change in plain words. Maya finds the matching operation, rehearses it on the twin and shows what it would do. Nothing is sent to the car.")
                .font(MayaType.body)
                .foregroundStyle(palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func requestField(_ palette: MayaPalette) -> some View {
        HStack(spacing: MayaSpace.s8) {
            TextField("For example: make the indicator blink five times instead of three", text: $request)
                .textFieldStyle(.plain)
                .font(MayaType.body)
                .padding(.horizontal, MayaSpace.s12)
                .frame(height: 34)
                .background(palette.raised.opacity(0.6), in: RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous).strokeBorder(palette.hairline, lineWidth: 1))
                .onSubmit { Task { await model.rehearse(request) } }
                .accessibilityLabel("Request")
            Button("Rehearse") { Task { await model.rehearse(request) } }
                .buttonStyle(LotusButtonStyle())
                .disabled(!model.isConnected || model.planRunning || request.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    @ViewBuilder
    private func outcome(_ palette: MayaPalette) -> some View {
        if let out = model.planOutcome {
            if let plan = out.plan, out.isPlan {
                PlanCard(plan: plan)
            } else {
                Card {
                    VStack(alignment: .leading, spacing: MayaSpace.s8) {
                        Text(out.kind == "no_match" ? PlanOutcome.noMatchText : (out.message ?? "No plan was made."))
                            .font(MayaType.headline)
                            .foregroundStyle(palette.text)
                        Text("No plan was made and nothing on the twin changed.")
                            .font(MayaType.body)
                            .foregroundStyle(palette.muted)
                    }
                    .padding(MayaSpace.s16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

private struct PlanCard: View {
    let plan: RehearsedPlan
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        Card(role: .hero) {
            VStack(alignment: .leading, spacing: MayaSpace.s16) {
                HStack(alignment: .firstTextBaseline, spacing: MayaSpace.s8) {
                    Text(plan.operationTitle).font(MayaType.headline).foregroundStyle(palette.text)
                    if plan.synthetic {
                        StatusCapsule("Synthetic stand-in channel", color: MayaPalette.info).fixedSize()
                            .help(plan.syntheticNote)
                    }
                    StatusCapsule(
                        plan.verification == "verified" ? "Verified" : "Unverified",
                        color: verificationColor(plan.verification)
                    ).fixedSize()
                }
                HStack(alignment: .top, spacing: MayaSpace.s32) {
                    fact("Current value", plan.value(plan.current), palette)
                    fact("Proposed value", plan.value(plan.proposed), palette)
                    fact("Read back on the twin", plan.value(plan.readback), palette)
                    fact("Matched the prediction", plan.matchedPrediction ? "Yes" : "No", palette)
                }
                VStack(alignment: .leading, spacing: MayaSpace.s8) {
                    Text("Frames the core would build").font(MayaType.legend).foregroundStyle(palette.muted)
                    ForEach(plan.frames) { f in frameRow(f, palette) }
                    frameRow(plan.predictedResponse, palette)
                    Text(plan.syntheticNote).font(MayaType.caption).foregroundStyle(palette.faint)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: MayaSpace.s8) {
                    block("Risk", plan.risk, palette)
                    block("Rollback", plan.rollback, palette)
                    block("On the car", plan.realCarRefusal, palette)
                }
                Rectangle().fill(palette.hairline).frame(height: 1)
                HStack {
                    Text(plan.banner).font(MayaType.bodyEmphasis).foregroundStyle(palette.text)
                    Spacer()
                    Button("Roll back on the twin") { Task { await model.rollbackTwin() } }
                        .buttonStyle(PressableButtonStyle())
                        .font(MayaType.bodyEmphasis)
                        .foregroundStyle(palette.muted)
                        .disabled(!(model.twinState?.canRollBack ?? false))
                }
            }
            .padding(MayaSpace.s20)
        }
    }

    private func verificationColor(_ verification: String) -> Color {
        switch VerificationTone.mark(verification) {
        case .ok: return MayaPalette.ok
        case .watch: return MayaPalette.watch
        case .fault: return MayaPalette.fault
        case .info: return MayaPalette.info
        }
    }

    private func fact(_ label: String, _ value: String, _ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(MayaType.legend).foregroundStyle(palette.muted)
            Text(value).font(MayaType.value(20)).foregroundStyle(palette.text)
        }
    }

    private func frameRow(_ f: PlanFrame, _ palette: MayaPalette) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MayaSpace.s12) {
            Text(f.purpose).font(MayaType.body).foregroundStyle(palette.muted).frame(width: 190, alignment: .leading)
            Text(formatHexPayload(f.payloadHex)).font(MayaType.code).foregroundStyle(palette.text)
            Text(f.canId ?? "no CAN ID").font(MayaType.caption).foregroundStyle(palette.faint)
        }
    }

    private func block(_ label: String, _ text: String, _ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(MayaType.legend).foregroundStyle(palette.muted)
            Text(text).font(MayaType.body).foregroundStyle(palette.text).fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct TwinStateSection: View {
    let state: TwinState
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        QuietSection(
            "Twin state",
            subtitle: "From the vehicle profile. A dash means the twin does not know the value. Nothing here was read from the car."
        ) {
            VStack(spacing: 0) {
                ForEach(Array(state.twin.controllers.enumerated()), id: \.element.id) { index, c in
                    row(c, palette)
                    if index < state.twin.controllers.count - 1 {
                        Rectangle().fill(palette.hairline).frame(height: 1)
                    }
                }
            }
        }
    }

    private func row(_ c: TwinController, _ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: MayaSpace.s4) {
            HStack(spacing: MayaSpace.s8) {
                Text(c.logicalAddress).font(MayaType.code).foregroundStyle(palette.muted).frame(width: 36, alignment: .leading)
                Text(c.role).font(MayaType.bodyEmphasis).foregroundStyle(palette.text)
                if c.synthetic {
                    StatusCapsule("Synthetic", color: MayaPalette.info).fixedSize()
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: MayaSpace.s24) {
                fact("Part number", TwinController.known(c.partNumber), palette)
                fact("Software", TwinController.known(c.softwareVersion), palette)
                fact("Coding", TwinController.known(c.coding), palette)
                fact("Faults", nil, palette)
            }
            ForEach(c.adaptations ?? []) { a in
                Text("\(a.name): \(a.value) \(a.unit) (allowed range \(a.min) to \(a.max))")
                    .font(MayaType.caption)
                    .foregroundStyle(palette.muted)
            }
        }
        .padding(.vertical, MayaSpace.s8)
        .padding(.leading, MayaSpace.s4)
    }

    private func fact(_ label: String, _ value: String?, _ palette: MayaPalette) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(MayaType.legend).foregroundStyle(palette.faint)
            Text(value ?? Reading.placeholder).font(MayaType.caption).foregroundStyle(value == nil ? palette.faint : palette.muted)
        }
    }
}
