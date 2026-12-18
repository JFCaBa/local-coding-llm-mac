// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "TetrisEngine",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "TetrisEngine"),
        .testTarget(name: "TetrisEngineTests", dependencies: ["TetrisEngine"]),
    ]
)
