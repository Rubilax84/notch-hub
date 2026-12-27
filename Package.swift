// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "NotchHub",
    platforms: [.macOS(.v26)],
    products: [.executable(name: "NotchHub", targets: ["NotchHub"])],
    targets: [
        .target(name: "Core"),
        .target(name: "ClaudeAdapter", dependencies: ["Core"]),
        .target(name: "NotchShell"),
        .target(name: "AgentsFeature", dependencies: ["Core", "NotchShell"]),
        .executableTarget(
            name: "NotchHub",
            dependencies: ["Core", "ClaudeAdapter", "NotchShell", "AgentsFeature"],
            path: "Sources/App"
        ),
        .testTarget(name: "CoreTests", dependencies: ["Core"]),
        .testTarget(name: "ClaudeAdapterTests", dependencies: ["ClaudeAdapter"]),
        .testTarget(name: "NotchShellTests", dependencies: ["NotchShell"]),
        .testTarget(name: "AgentsFeatureTests", dependencies: ["AgentsFeature"]),
    ]
)
