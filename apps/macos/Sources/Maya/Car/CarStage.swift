import MayaKit
import MayaUI
import SceneKit
import SwiftUI

/// The car, to turn over in the hand: drag to turn it, pinch to come closer, double-click to
/// step back. Sensors show through the body. The nearest one to the pointer is picked out, so
/// a small dot is easy to hit.
struct CarStage: NSViewRepresentable {
    enum Mark: Equatable { case quiet, watch }

    var car: CarModel
    var marks: [String: Mark]
    /// The sensor shown now, by hover or by choice.
    var shown: String?
    /// The sensor the camera is on.
    var held: String?
    var solid: Bool
    var palette: MayaPalette
    var reduceMotion: Bool
    var onHover: (String?) -> Void
    var onPick: (String?) -> Void
    /// Where the shown sensor is in the view, for its label.
    var onAnchor: (CGPoint?) -> Void

    func makeNSView(context: Context) -> CarStageView { CarStageView(car: car) }

    func updateNSView(_ view: CarStageView, context: Context) {
        view.onHover = onHover
        view.onPick = onPick
        view.onAnchor = onAnchor
        view.apply(marks: marks, shown: shown, held: held, solid: solid, palette: palette, reduceMotion: reduceMotion)
    }

    static func dismantleNSView(_ view: CarStageView, coordinator: ()) { view.stop() }
}

/// A value that follows its target on a critically damped spring, so it can be redirected
/// mid-flight without a jump.
private struct Follower {
    var value: Double
    var target: Double
    var velocity = 0.0

    init(_ value: Double) {
        self.value = value
        target = value
    }

    var settled: Bool { abs(value - target) < 0.0005 && abs(velocity) < 0.0005 }

    mutating func step(_ dt: Double, response: Double) {
        let omega = 2 * .pi / response
        let gap = value - target
        let pull = (velocity + omega * gap) * dt
        let decay = exp(-omega * dt)
        velocity = (velocity - omega * pull) * decay
        value = target + (gap + pull) * decay
        if settled { (value, velocity) = (target, 0) }
    }

    mutating func jump() { (value, velocity) = (target, 0) }
}

final class CarStageView: SCNView {
    var onHover: (String?) -> Void = { _ in }
    var onPick: (String?) -> Void = { _ in }
    var onAnchor: (CGPoint?) -> Void = { _ in }

    private enum View {
        static let yaw = 0.72, pitch = 0.24, distance = 6.3
        static let centre = SIMD3(2.34, 0.62, 0.0)
        static let closest = 2.0, farthest = 13.0
        /// How near the pointer has to be to a sensor, in points.
        static let reach: CGFloat = 22
    }

    private let car: CarModel
    private let eye = SCNNode()
    private let ring = SCNNode(geometry: SCNTorus(ringRadius: 1.9, pipeRadius: 0.13))
    private let pulse = SCNNode(geometry: SCNSphere(radius: 0.016))
    private var sensors: [String: SCNNode] = [:]
    private var wires: [String: SCNNode] = [:]
    private var units: [String: SCNNode] = [:]
    private var skins: [SCNMaterial] = []

    private var yaw = Follower(View.yaw), pitch = Follower(View.pitch), distance = Follower(View.distance)
    private var focus = [Follower(View.centre.x), Follower(View.centre.y), Follower(View.centre.z)]
    private var solid = false
    private var halos: [SCNNode] = []
    private var body = Follower(0)
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var dragged = false

    private var marks: [String: CarStage.Mark] = [:]
    private var shown: String?
    private var held: String?
    private var palette: MayaPalette?
    private var reduceMotion = false
    private var anchor: CGPoint?

    init(car: CarModel) {
        self.car = car
        super.init(frame: .zero, options: nil)
        let stage = SCNScene()
        // The model is kept between visits, so it moves to the newest stage.
        car.root.removeFromParentNode()
        stage.rootNode.addChildNode(car.root)
        scene = stage
        backgroundColor = .clear
        antialiasingMode = .multisampling4X
        autoenablesDefaultLighting = false
        setAccessibilityElement(false)
        dress()
        eye.camera = SCNCamera()
        eye.camera?.fieldOfView = 24
        eye.camera?.zNear = 0.1
        eye.camera?.zFar = 60
        stage.rootNode.addChildNode(eye)
        pointOfView = eye
        light(stage.rootNode)
        if MomentLedger.claim("car.arrives") { yaw.value -= 0.5; distance.value += 1.6 }
        place()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    func stop() {
        link?.invalidate()
        link = nil
    }

    // MARK: Dressing the model

    /// Edges that face away from the eye are drawn stronger, which is what makes glass read as
    /// a shape. `body` runs from see-through (0) to painted (1).
    private static let skin = """
    #pragma arguments
    float3 ink;
    float body;
    float rim;
    #pragma transparent
    #pragma body
    float facing = abs(dot(normalize(_surface.view), normalize(_surface.normal)));
    float edge = pow(1.0 - facing, 2.4);
    float clear = rim * (0.045 + edge);
    float alpha = mix(clear, 1.0, body);
    _output.color = float4(mix(ink, _output.color.rgb, body) * alpha, alpha);
    """

    private func dress() {
        for (kind, rim) in [("body", 0.55), ("glass", 0.3), ("well", 0.0), ("dark", 0.12), ("lamp", 0.35), ("seam", 3.2), ("light", 1.6), ("part_seats", 0.4), ("part_cabin", 0.4), ("part_tank", 0.4)] {
            let material = SCNMaterial()
            material.lightingModel = .blinn
            material.shaderModifiers = [.fragment: Self.skin]
            material.setValue(rim, forKey: "rim")
            material.name = kind
            // Openings are single sheets, seen from either side.
            material.isDoubleSided = kind == "dark" || kind == "well"
            skins.append(material)
            for part in car.parts(kind) {
                part.node.geometry?.materials = [material]
                part.node.renderingOrder = kind.hasPrefix("part") ? 5 : 10
            }
        }
        let ghosts = ["seats", "cabin", "tank"]
        for (kind, name) in [("trim", "trim"), ("part", "part"), ("wheel", "tyre"), ("rim", "rim")] {
            let material = SCNMaterial()
            material.lightingModel = .blinn
            material.name = name
            for part in car.parts(kind) where !ghosts.contains(part.name) { part.node.geometry?.materials = [material] }
            skins.append(material)
        }
        for part in car.parts("unit") {
            part.node.geometry?.materials = [flat(.blinn)]
            units[part.name] = part.node
        }
        for part in car.parts("wire") {
            part.node.geometry?.materials = [flat(.constant, through: true)]
            part.node.renderingOrder = 20
            part.node.isHidden = true
            wires[part.name] = part.node
        }
        for part in car.parts("sensor") {
            part.node.geometry?.materials = [flat(.constant, through: true)]
            part.node.renderingOrder = 30
            sensors[part.name] = part.node
            // On the painted car a pale edge keeps a dark dot clear of the lamps and tyres.
            if let edge = part.node.geometry?.copy() as? SCNGeometry {
                edge.materials = [flat(.constant, through: true)]
                edge.firstMaterial?.diffuse.contents = NSColor(Self.paper.raised)
                let halo = SCNNode(geometry: edge)
                halo.renderingOrder = 29
                halo.scale = SCNVector3(1.35, 1.35, 1.35)
                part.node.addChildNode(halo)
                halos.append(halo)
            }
        }
        for (node, order) in [(ring, 31), (pulse, 32)] {
            node.geometry?.materials = [flat(.constant, through: true)]
            node.renderingOrder = order
            node.isHidden = true
            car.root.addChildNode(node)
        }
    }

    private func flat(_ model: SCNMaterial.LightingModel, through: Bool = false) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = model
        material.readsFromDepthBuffer = !through
        material.writesToDepthBuffer = !through
        return material
    }

    private func light(_ root: SCNNode) {
        func add(_ type: SCNLight.LightType, _ intensity: CGFloat, from: SCNVector3 = SCNVector3Zero) {
            let node = SCNNode()
            node.light = SCNLight()
            node.light?.type = type
            node.light?.intensity = intensity
            node.position = from
            node.look(at: SCNVector3Zero)
            root.addChildNode(node)
        }
        add(.ambient, 130)
        add(.directional, 640, from: SCNVector3(-3, 7, -4))
        add(.directional, 210, from: SCNVector3(5, 2, 6))
    }

    // MARK: State from the page

    func apply(
        marks: [String: CarStage.Mark], shown: String?, held: String?, solid: Bool,
        palette: MayaPalette, reduceMotion: Bool
    ) {
        self.reduceMotion = reduceMotion
        let repaint = palette != self.palette || marks != self.marks
        let moved = shown != self.shown || solid != self.solid
        (self.marks, self.palette, self.shown, self.solid) = (marks, palette, shown, solid)
        if repaint { paint(palette) }
        if repaint || moved { highlight(solid ? Self.paper : palette) }
        body.target = solid ? 1 : 0
        if held != self.held {
            self.held = held
            frame(held)
        }
        wake()
    }

    /// The owner's car is white in both themes, so what is drawn on it takes the light theme's inks.
    private static let paper = MayaPalette(.light)

    private func paint(_ palette: MayaPalette) {
        let ink = NSColor(palette.text).usingColorSpace(.sRGB) ?? .white
        let dark = palette.scheme == .dark
        for material in skins {
            switch material.name {
            case "body", "glass", "well", "dark", "lamp", "seam", "light", "part_seats", "part_cabin", "part_tank":
                material.setValue(SCNVector3(ink.redComponent, ink.greenComponent, ink.blueComponent), forKey: "ink")
                material.diffuse.contents = NSColor(skinColor(material.name))
                material.specular.contents = NSColor(Self.paper.faint)
                material.shininess = 0.45
                if material.name == "body" {  // lifts the shaded side, so it reads as white and not grey
                    material.emission.contents = NSColor(Self.paper.raised)
                    material.emission.intensity = 0.07
                }
            case "trim": material.diffuse.contents = NSColor(dark ? palette.muted : palette.faint)
            case "tyre": material.diffuse.contents = NSColor(dark ? palette.raised : palette.muted)
            default: material.diffuse.contents = NSColor(dark ? palette.faint : palette.hover)
                material.specular.contents = NSColor(dark ? palette.faint : palette.surface)
                material.shininess = 0.3
            }
        }
    }

    /// The painted car: white panels, dark openings and joints.
    private func skinColor(_ kind: String?) -> Color {
        switch kind {
        case "glass", "well", "dark", "seam": Self.paper.text
        case "lamp": Self.paper.muted
        default: Self.paper.raised
        }
    }

    /// Lights the shown sensor's way to the gateway: its wire, its controller, and the bus on.
    private func highlight(_ palette: MayaPalette) {
        let route = shown.map(route) ?? []
        let gold = NSColor(palette.lotus)
        for (code, node) in wires {
            node.isHidden = !route.contains(code)
            node.geometry?.firstMaterial?.diffuse.contents = gold
        }
        let stops = Set(route.compactMap { car.layout.wires[$0]?.to } + route.compactMap { car.layout.wires[$0]?.from })
        for (code, node) in units {
            node.geometry?.firstMaterial?.diffuse.contents = stops.contains(code) ? gold : NSColor(palette.faint)
        }
        for (code, node) in sensors {
            let tint: Color = code == shown ? palette.lotus : (marks[code] == .watch ? palette.watch : palette.text)
            node.geometry?.firstMaterial?.diffuse.contents = NSColor(tint)
        }
        for halo in halos { halo.isHidden = !solid }
        ring.isHidden = shown == nil
        ring.geometry?.firstMaterial?.diffuse.contents = gold
        pulse.geometry?.firstMaterial?.diffuse.contents = NSColor(palette.text)
        send(route)
    }

    /// The cables a reading passes through, in order.
    private func route(_ code: String) -> [String] {
        var route: [String] = []
        var next: String? = code
        while let cable = next, let wire = car.layout.wires[cable], !route.contains(cable) {
            route.append(cable)
            next = wire.to == "J533" ? "obd" : wire.to
        }
        return route
    }

    /// One dot runs the route once, from the sensor to the socket, so the direction is seen.
    private func send(_ route: [String]) {
        pulse.removeAllActions()
        pulse.isHidden = true
        guard !reduceMotion, !route.isEmpty else { return }
        let points = route.flatMap { car.layout.wires[$0]?.path ?? [] }.map { SCNVector3($0[0], $0[1], $0[2]) }
        guard let first = points.first else { return }
        pulse.position = first
        let steps = zip(points, points.dropFirst()).map { a, b in
            let length = simd_distance(SIMD3<Float>(a), SIMD3<Float>(b))
            return SCNAction.move(to: b, duration: Double(length) / 1.9)
        }
        pulse.runAction(.sequence([.wait(duration: 0.12), .unhide()] + steps + [.hide()]))
    }

    // MARK: The camera

    private func frame(_ code: String?) {
        guard let code, let at = car.layout.sensors[code] else {
            (yaw.target, pitch.target, distance.target) = (nearest(View.yaw), View.pitch, View.distance)
            aim(View.centre)
            return
        }
        let spot = SIMD3(Double(at[0]), Double(at[1]), Double(at[2]))
        let left = spot.z <= 0
        let rear = spot.x > View.centre.x
        yaw.target = nearest((left ? 1 : -1) * (rear ? 2.2 : 0.75))
        pitch.target = 0.42
        distance.target = 4.2
        // Aim between the sensor and the socket, so the whole route stays in the picture.
        let socket = car.layout.units["obd"].map { SIMD3(Double($0[0]), Double($0[1]), Double($0[2])) } ?? spot
        let span = simd_distance(spot, socket)
        aim(spot + (socket - spot) * 0.38)
        distance.target += max(0, span - 1.0) * 1.5
    }

    private func aim(_ at: SIMD3<Double>) {
        for i in 0..<3 { focus[i].target = at[i] }
    }

    /// The same heading, reached the short way round.
    private func nearest(_ heading: Double) -> Double {
        heading + ((yaw.value - heading) / (2 * .pi)).rounded() * 2 * .pi
    }

    private func wake() {
        guard link == nil else { return }
        last = 0
        let link = displayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func tick(_ link: CADisplayLink) {
        let dt = last == 0 ? 1.0 / 60 : min(link.timestamp - last, 0.05)
        last = link.timestamp
        advance(dt)
        if ([yaw, pitch, distance, body] + focus).allSatisfy(\.settled) { stop() }
    }

    private func advance(_ dt: Double) {
        let quick = dragged ? 0.16 : 0.75
        if reduceMotion {
            yaw.jump(); pitch.jump(); distance.jump(); body.jump()
            for i in 0..<3 { focus[i].jump() }
        } else {
            yaw.step(dt, response: quick)
            pitch.step(dt, response: quick)
            distance.step(dt, response: quick)
            body.step(dt, response: 0.5)
            for i in 0..<3 { focus[i].step(dt, response: 0.75) }
        }
        place()
    }

    #if DEBUG
    /// The camera where it is going, for captures.
    func settle() {
        yaw.jump(); pitch.jump(); distance.jump(); body.jump()
        for i in 0..<3 { focus[i].jump() }
        place()
        onAnchor(anchor)
    }

    /// One step of the camera, for filming at a steady rate.
    func film(_ dt: Double) -> NSImage {
        stop()
        advance(dt)
        return snapshot()
    }

    func settledPicture() -> NSImage {
        settle()
        return snapshot()
    }
    #endif

    private func place() {
        let at = SIMD3(focus[0].value, focus[1].value, focus[2].value)
        // A narrow page steps back, so the car always fits its width.
        let shape = Double(bounds.width / max(bounds.height, 1))
        let away = distance.value * max(1, 1.75 / max(shape, 0.5))
        let from = at + away * SIMD3(-cos(yaw.value) * cos(pitch.value), sin(pitch.value), -sin(yaw.value) * cos(pitch.value))
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        eye.position = SCNVector3(from.x, from.y, from.z)
        eye.look(at: SCNVector3(at.x, at.y, at.z), up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
        for material in skins where material.shaderModifiers != nil {
            // Seats stay glass: they only give the car its scale.
            let value = material.name?.hasPrefix("part") == true ? 0 : body.value
            material.setValue(value, forKey: "body")
            material.writesToDepthBuffer = value > 0.5
        }
        // Sensors keep one size on screen, whatever the distance.
        for (code, node) in sensors {
            let gap = simd_distance(SIMD3<Double>(node.simdWorldPosition), from)
            let size = gap * (code == shown ? 0.26 : marks[code] == .watch ? 0.24 : 0.15)
            node.scale = SCNVector3(size, size, size)
        }
        if let shown, let node = sensors[shown] {
            ring.simdPosition = ring.parent?.simdConvertPosition(node.simdWorldPosition, from: nil) ?? node.simdPosition
            let size = simd_distance(SIMD3<Double>(node.simdWorldPosition), from) * 0.0042
            ring.scale = SCNVector3(size, size, size)
            ring.look(at: eye.position, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 1, 0))
        }
        SCNTransaction.commit()
        report()
    }

    private func spot(_ code: String) -> CGPoint? {
        guard let node = sensors[code] else { return nil }
        // Worked out here, not by `projectPoint`, which answers for the last frame drawn.
        let at = eye.simdConvertPosition(node.simdWorldPosition, from: nil)
        guard at.z < 0 else { return nil }
        let scale = bounds.height / 2 / tan(CGFloat(eye.camera?.fieldOfView ?? 24) * .pi / 360) / CGFloat(-at.z)
        return CGPoint(x: bounds.width / 2 + CGFloat(at.x) * scale, y: bounds.height / 2 - CGFloat(at.y) * scale)
    }

    private func report() {
        let now = shown.flatMap(spot)
        guard now != anchor else { return }
        anchor = now
        // After this update pass: the page may be the one asking for it.
        DispatchQueue.main.async { [weak self] in self.map { $0.onAnchor($0.anchor) } }
    }

    override func layout() {
        super.layout()
        place()
    }

    // MARK: The pointer

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self
        ))
    }

    private func sensor(at event: NSEvent) -> String? {
        let at = convert(event.locationInWindow, from: nil)
        let point = CGPoint(x: at.x, y: bounds.height - at.y)
        return sensors.keys
            .compactMap { code in spot(code).map { (code, hypot($0.x - point.x, $0.y - point.y)) } }
            .filter { $0.1 <= View.reach }
            .min { $0.1 < $1.1 }?.0
    }

    override func mouseMoved(with event: NSEvent) {
        let code = sensor(at: event)
        (code == nil ? NSCursor.openHand : .pointingHand).set()
        onHover(code)
    }

    override func mouseExited(with event: NSEvent) {
        NSCursor.arrow.set()
        onHover(nil)
    }

    override func mouseDown(with event: NSEvent) { dragged = false }

    override func mouseDragged(with event: NSEvent) {
        dragged = true
        NSCursor.closedHand.set()
        yaw.target += event.deltaX * 0.0085
        pitch.target = min(max(pitch.target + event.deltaY * 0.006, -0.02), 1.45)
        wake()
    }

    override func mouseUp(with event: NSEvent) {
        NSCursor.openHand.set()
        guard !dragged else { return }
        let code = sensor(at: event)
        if code == nil, event.clickCount == 2 { frame(nil); wake() }
        if code != nil || event.clickCount == 1 { onPick(code) }
    }

    override func magnify(with event: NSEvent) {
        distance.target = min(max(distance.target / (1 + event.magnification), View.closest), View.farthest)
        wake()
    }

    /// Scrolling belongs to the page.
    override func scrollWheel(with event: NSEvent) { nextResponder?.scrollWheel(with: event) }
}
