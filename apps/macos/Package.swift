// swift-tools-version:5.10
// Maya macOS shell. `MayaKit` holds the stdio RPC client and app model (no SwiftUI),
// `Maya` is the SwiftUI app. Build/test: see README "macOS app".
import PackageDescription

let package = Package(
    name: "Maya",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Maya", targets: ["Maya"]),
        .library(name: "MayaKit", targets: ["MayaKit"]),
        .library(name: "MayaUI", targets: ["MayaUI"]),
    ],
    targets: [
        .target(name: "MayaKit"),
        .target(name: "MayaUI", dependencies: ["MayaKit"]),
        .executableTarget(name: "Maya", dependencies: ["MayaKit", "MayaUI"], resources: [.copy("Car/Model")]),
        .testTarget(name: "MayaKitTests", dependencies: ["MayaKit"]),
        .testTarget(name: "MayaUITests", dependencies: ["MayaUI"]),
    ]
)
