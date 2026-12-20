// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "HueWidget",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "HueWidget", targets: ["HueWidget"])],
    targets: [
        .target(name: "HueCore"),
        .executableTarget(name: "HueWidget", dependencies: ["HueCore"]),
        .testTarget(name: "HueCoreTests", dependencies: ["HueCore"])
    ]
)
