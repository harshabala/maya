import MayaKit
import MayaUI
import SwiftUI

/// Health (PRD §6.1, §6.2): the car itself. Hover over a sensor to see what it is, how it
/// measures, how it reaches Maya, and anything Maya has noticed about it. Click to hold it.
struct HealthView: View {
    @Environment(AppModel.self) private var model
    @State private var car: CarModel?
    @State private var missing = false
    @State private var hovered: String?
    @State private var anchor: CGPoint?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let stage: CGFloat = 520
    private var shown: String? { hovered ?? model.carSensor }

    var body: some View {
        ScrollViewReader { scroll in page(scroll) }
    }

    private func page(_ scroll: ScrollViewProxy) -> some View {
        let palette = MayaPalette(colorScheme)
        return Page(
            item: .health,
            subtitle: "Where every sensor sits, and what Maya makes of it.",
            accessory: {
                if model.demoFindingsEnabled {
                    StatusCapsule(FindingsPresentation.demoMarker, tone: .info)
                        .help(model.insightReport?.sourceLabel ?? "")
                }
                if model.isConnected {
                    Button(model.demoFindingsEnabled ? "Hide demo data" : "Show demo data") {
                        Task { await model.setDemoFindings(!model.demoFindingsEnabled) }
                    }
                    .buttonStyle(QuietButtonStyle())
                }
            }
        ) {
            Card(role: .hero) {
                HStack(spacing: 0) {
                    ZStack(alignment: .topLeading) {
                        if let car { picture(car, palette).transition(.opacity) }
                        if missing {
                            Text("The car model is missing from this copy of Maya. The sensors are listed below.")
                                .font(MayaType.body)
                                .foregroundStyle(palette.muted)
                                .padding(MayaSpace.s24)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: stage)
                    Rule(.vertical)
                    CarPanel(sensor: shown.flatMap(CarSensor.named))
                        .frame(width: 304, height: stage, alignment: .top)
                }
            }
            .id("car")
            WeakSpots()
            SensorIndex(hovered: $hovered)
        }
        .onExitCommand { model.carSensor = nil }
        // The car may be out of sight when a sensor further down the page is picked.
        .onChange(of: model.carSensor) { _, sensor in
            guard sensor != nil else { return }
            withAnimation(MayaMotion.choose(MayaMotion.screen, reduceMotion: reduceMotion)) { scroll.scrollTo("car", anchor: .top) }
        }
        // Arriving from Home, the weak spot is what was asked for.
        .onAppear { if let spot = model.weakSpot { scroll.scrollTo(spot, anchor: .top) } }
        .task {
            let loaded = await CarModel.load()
            withAnimation(MayaMotion.choose(MayaMotion.curve(0.4), reduceMotion: reduceMotion)) { car = loaded }
            missing = loaded == nil
        }
    }

    private func picture(_ car: CarModel, _ palette: MayaPalette) -> some View {
        CarStage(
            car: car,
            marks: Dictionary(uniqueKeysWithValues: CarSensor.all.map {
                ($0.code, (model.verdict($0) ?? .steady) >= .watch ? .watch : .quiet)
            }),
            shown: shown, held: model.carSensor, solid: model.carPainted, palette: palette, reduceMotion: reduceMotion,
            onHover: { if hovered != $0 { hovered = $0 } },
            onPick: { model.carSensor = $0 == model.carSensor ? nil : $0 },
            onAnchor: { anchor = $0 }
        )
        .accessibilityHidden(true)
        .overlay(alignment: .topLeading) {
            if let anchor, let sensor = shown.flatMap(CarSensor.named) {
                Text(sensor.name)
                    .font(MayaType.bodyEmphasis)
                    .foregroundStyle(palette.text)
                    .padding(.horizontal, MayaSpace.s8)
                    .padding(.vertical, MayaSpace.s4)
                    .background(palette.raised, in: RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: MayaRadius.control, style: .continuous).strokeBorder(palette.hairlineStrong))
                    .fixedSize()
                    .position(x: anchor.x, y: anchor.y - 32)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottomLeading) {
            HStack(spacing: MayaSpace.s12) {
                Button {
                    model.carPainted.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Icon(model.carPainted ? .eye : .cube, size: MayaIconSize.small)
                        Text(model.carPainted ? "See through it" : "Show the body")
                    }
                }
                .buttonStyle(QuietButtonStyle())
                if model.carSensor != nil {
                    Button("Whole car") { model.carSensor = nil }
                        .buttonStyle(QuietButtonStyle())
                        .transition(.opacity)
                }
                Spacer(minLength: 0)
                Text("Drag to turn. Pinch to come closer.")
                    .font(MayaType.caption)
                    .foregroundStyle(palette.faint)
            }
            .padding(MayaSpace.s16)
            .animation(MayaMotion.choose(MayaMotion.fade, reduceMotion: reduceMotion), value: model.carSensor)
        }
        .clipped()
    }
}

/// Every sensor by system: the same choice without the picture, for the keyboard and VoiceOver.
private struct SensorIndex: View {
    @Binding var hovered: String?
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = MayaPalette(colorScheme)
        QuietSection("All sensors") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 232), spacing: MayaSpace.s24, alignment: .top)], alignment: .leading, spacing: MayaSpace.s24) {
                ForEach(CarSensor.System.allCases, id: \.self) { system in
                    VStack(alignment: .leading, spacing: MayaSpace.s2) {
                        HStack(spacing: MayaSpace.s8) {
                            Icon(system.icon, size: MayaIconSize.regular)
                            Text(system.rawValue)
                        }
                        .font(MayaType.bodyEmphasis)
                        .foregroundStyle(palette.muted)
                        .padding(.horizontal, MayaSpace.s8)
                        .padding(.bottom, MayaSpace.s4)
                        ForEach(CarSensor.all.filter { $0.system == system }) { row($0, palette) }
                    }
                }
            }
        }
    }

    private func row(_ sensor: CarSensor, _ palette: MayaPalette) -> some View {
        let verdict = model.verdict(sensor)
        let selected = model.carSensor == sensor.code
        return Button { model.carSensor = selected ? nil : sensor.code } label: {
            HStack(spacing: MayaSpace.s8) {
                Text(sensor.name)
                    .font(MayaType.body)
                    .foregroundStyle(palette.text)
                    .lineLimit(1)
                Spacer(minLength: MayaSpace.s8)
                if let verdict {
                    if verdict >= .watch {
                        Text(verdict.label)
                            .font(MayaType.caption)
                            .foregroundStyle(palette.tone(verdict.tone))
                    }
                    Icon(verdict.icon, size: MayaIconSize.small)
                        .foregroundStyle(verdict >= .watch ? palette.tone(verdict.tone) : palette.faint)
                        .help(verdict.label)
                }
            }
            .padding(.horizontal, MayaSpace.s8)
            .frame(height: 30)
            .mayaSelectionChrome(isSelected: selected)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .onHover { inside in
            if inside { hovered = sensor.code } else if hovered == sensor.code { hovered = nil }
        }
        .accessibilityLabel(verdict.map { "\(sensor.name), \($0.label)" } ?? sensor.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
