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
        .target(name: "Limits"),
        .target(name: "Programs"),
        .target(name: "ClaudeLimits", dependencies: ["Limits", "Programs"]),
        .target(name: "CodexLimits", dependencies: ["Limits", "Programs"]),
        .target(name: "AntigravityLimits", dependencies: ["Limits", "Programs"]),
        .target(name: "LimitsFeature", dependencies: ["Limits", "HubKit", "NotchShell"]),
        .target(name: "CodeHosts"),
        .target(name: "HostPrograms", dependencies: ["Programs"]),
        .target(name: "GitHubCode", dependencies: ["CodeHosts", "HostPrograms", "Programs"]),
        .target(name: "GitLabCode", dependencies: ["CodeHosts", "HostPrograms", "Programs"]),
        .target(name: "MacNews", dependencies: ["CodeHosts"]),
        .target(name: "CodeFeature", dependencies: ["CodeHosts", "HubKit", "NotchShell"]),
        .executableTarget(
            name: "NotchHub",
            dependencies: [
                "Core", "ClaudeAdapter", "Transport", "NotchShell", "HubKit", "AgentsFeature",
                "Limits", "ClaudeLimits", "CodexLimits", "AntigravityLimits", "LimitsFeature",
                "CodeHosts", "GitHubCode", "GitLabCode", "MacNews", "CodeFeature",
            ],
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
        .testTarget(name: "LimitsTests", dependencies: ["Limits"]),
        .testTarget(name: "LimitSourcesTests", dependencies: [
            "Limits", "Programs", "ClaudeLimits", "CodexLimits", "AntigravityLimits", "TestSupport",
        ]),
        .testTarget(name: "CodeHostsTests", dependencies: ["CodeHosts"]),
        .testTarget(name: "CodeSourcesTests", dependencies: [
            "CodeHosts", "HostPrograms", "Programs", "GitHubCode", "GitLabCode", "MacNews", "TestSupport",
        ]),
        .testTarget(name: "CodeFeatureTests", dependencies: ["CodeFeature", "CodeHosts", "HubKit", "NotchShell", "TestSupport"]),
        .testTarget(name: "LimitsFeatureTests", dependencies: ["LimitsFeature", "Limits", "HubKit", "NotchShell", "TestSupport"]),
    ]
)
