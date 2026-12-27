// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "NotchHub",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "NotchHub", targets: ["NotchHub"]),
        .executable(name: "notch-hook", targets: ["notch-hook"]),
    ],
    targets: [
        .target(name: "Core"),
        .target(name: "Transport"),
        .target(name: "ClaudeAdapter", dependencies: ["Core", "Transport"]),
        .target(name: "NotchShell"),
        .target(name: "HubKit", dependencies: ["NotchShell"]),
        .target(name: "AgentsFeature", dependencies: ["Core", "HubKit", "NotchShell"]),
        .executableTarget(
            name: "NotchHub",
            dependencies: ["Core", "ClaudeAdapter", "Transport", "NotchShell", "HubKit", "AgentsFeature"],
            path: "Sources/App"
        ),
        .executableTarget(name: "notch-hook", dependencies: ["Transport"], path: "Sources/Hook"),
        .target(name: "TestSupport", dependencies: ["Core", "HubKit", "NotchShell"], path: "Tests/Support"),
        .testTarget(name: "CoreTests", dependencies: ["Core", "TestSupport"]),
        .testTarget(name: "TransportTests", dependencies: ["Transport", "TestSupport"]),
        .testTarget(name: "ClaudeAdapterTests", dependencies: ["ClaudeAdapter", "Transport", "TestSupport"]),
        .testTarget(name: "HookTests", dependencies: ["notch-hook", "Transport", "TestSupport"]),
        .testTarget(name: "AppTests", dependencies: ["NotchHub", "notch-hook", "TestSupport"]),
        .testTarget(name: "NotchShellTests", dependencies: ["NotchShell", "TestSupport"]),
        .testTarget(name: "HubKitTests", dependencies: ["HubKit", "NotchShell", "TestSupport"]),
        .testTarget(name: "AgentsFeatureTests", dependencies: ["AgentsFeature", "TestSupport"]),
    ]
)
