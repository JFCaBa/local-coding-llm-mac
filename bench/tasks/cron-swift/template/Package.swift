// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "CronKit",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "CronKit"),
        .testTarget(name: "CronKitTests", dependencies: ["CronKit"]),
    ]
)
