import Foundation
import SceneKit

/// The car drawn in Blender by `design/car/build_car.py`, and where each cable runs.
/// Its shape and every position in it are drawn, not measured on the car.
@MainActor
struct CarModel {
    struct Layout: Decodable {
        struct Wire: Decodable { var from: String; var to: String; var path: [[Float]] }
        var sensors: [String: [Float]]
        var units: [String: [Float]]
        var wires: [String: Wire]
    }

    let root: SCNNode
    let layout: Layout

    private static var loaded: CarModel?

    /// Read off the main thread once, then kept: the page opens at once after the first time.
    static func load() async -> CarModel? {
        if let loaded { return loaded }
        guard let model = file("octavia.usdz"), let json = file("octavia.json") else { return nil }
        let read = await Task.detached(priority: .userInitiated) { () -> Parts? in
            guard let scene = try? SCNScene(url: model), let data = try? Data(contentsOf: json),
                  let layout = try? JSONDecoder().decode(Layout.self, from: data)
            else { return nil }
            return Parts(root: scene.rootNode, layout: layout)
        }.value
        guard let read else { return nil }
        loaded = CarModel(root: read.root, layout: read.layout)
        return loaded
    }

    /// Handed over once, from the loading task to the main actor, and never used by both.
    private struct Parts: @unchecked Sendable {
        let root: SCNNode
        let layout: Layout
    }

    /// The packaged app keeps the model in its own Resources; a development build in SwiftPM's.
    private static func file(_ name: String) -> URL? {
        if let packaged = Bundle.main.resourceURL?.appendingPathComponent("Model/\(name)"),
           FileManager.default.fileExists(atPath: packaged.path) {
            return packaged
        }
        guard Bundle.main.bundleURL.pathExtension != "app" else { return nil }
        return Bundle.module.url(forResource: "Model/\(name)", withExtension: nil)
    }

    /// Parts whose Blender name starts with `kind`. USD turns the dots in a name into underscores.
    func parts(_ kind: String) -> [(name: String, node: SCNNode)] {
        var found: [(String, SCNNode)] = []
        root.enumerateHierarchy { node, _ in
            guard node.geometry != nil, let name = node.name ?? node.parent?.name else { return }
            if name == kind || name.hasPrefix(kind + "_") {
                found.append((String(name.dropFirst(kind.count + 1)), node))
            }
        }
        return found
    }
}
