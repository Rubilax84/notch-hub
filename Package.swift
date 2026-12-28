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
        .target(name: "VisibleText"),
        .target(name: "Core"),
        .target(name: "Transport"),
        .target(name: "ClaudeAdapter", dependencies: ["Core", "Transport", "VisibleText"]),
        .target(name: "NotchShell"),
        .target(name: "HubStyle"),
        .target(name: "SettingsWindow"),
        .target(name: "HubKit", dependencies: ["HubStyle", "NotchShell"]),
        .target(name: "AgentsFeature", dependencies: ["Core", "HubKit", "HubStyle", "NotchShell", "VisibleText"]),
        .target(name: "LoadCore", dependencies: ["VisibleText"]),
        .target(name: "MacLoad", dependencies: ["LoadCore"]),
        .target(name: "LoadFeature", dependencies: ["LoadCore", "HubKit", "HubStyle", "NotchShell"]),
        .target(name: "Limits", dependencies: ["VisibleText"]),
        .target(name: "Programs"),
        .target(name: "ClaudeLimits", dependencies: ["Limits", "Programs"]),
        .target(name: "CodexLimits", dependencies: ["Limits", "Programs"]),
        .target(name: "AntigravityLimits", dependencies: ["Limits", "Programs"]),
        .target(name: "LimitsFeature", dependencies: ["Limits", "HubKit", "HubStyle", "NotchShell"]),
        .target(name: "CodeHosts", dependencies: ["VisibleText"]),
        .target(name: "HostPrograms", dependencies: ["Programs"]),
        .target(name: "GitHubCode", dependencies: ["CodeHosts", "HostPrograms", "Programs"]),
        .target(name: "GitLabCode", dependencies: ["CodeHosts", "HostPrograms", "Programs"]),
        .target(name: "MacNews", dependencies: ["CodeHosts"]),
        .target(name: "CodeFeature", dependencies: ["CodeHosts", "HubKit", "HubStyle", "NotchShell"]),
        .executableTarget(
            name: "NotchHub",
            dependencies: [
                "Core", "ClaudeAdapter", "Transport", "NotchShell", "HubKit", "HubStyle", "SettingsWindow", "AgentsFeature",
                "Limits", "ClaudeLimits", "CodexLimits", "AntigravityLimits", "LimitsFeature", "MacLoad", "LoadFeature",
                "CodeHosts", "GitHubCode", "GitLabCode", "MacNews", "CodeFeature",
            ],
            path: "Sources/App"
        ),
        .executableTarget(name: "notch-hook", dependencies: ["Transport"], path: "Sources/Hook"),
        .target(name: "TestSupport", dependencies: ["Core", "HubKit", "HubStyle", "NotchShell"], path: "Tests/Support"),
        .testTarget(name: "VisibleTextTests", dependencies: ["VisibleText"]),
        .testTarget(name: "CoreTests", dependencies: ["Core", "TestSupport"]),
        .testTarget(name: "TransportTests", dependencies: ["Transport", "TestSupport"]),
        .testTarget(name: "ClaudeAdapterTests", dependencies: ["ClaudeAdapter", "Transport", "TestSupport"]),
        .testTarget(name: "HookTests", dependencies: ["notch-hook", "Transport", "TestSupport"]),
        .testTarget(name: "AppTests", dependencies: [
            "NotchHub", "notch-hook", "SettingsWindow", "TestSupport", "AgentsFeature", "CodeFeature", "CodeHosts", "Core", "HubKit", "Limits", "LimitsFeature", "LoadCore", "LoadFeature", "NotchShell",
        ]),
        .testTarget(name: "NotchShellTests", dependencies: ["NotchShell", "TestSupport"]),
        .testTarget(name: "SettingsWindowTests", dependencies: ["SettingsWindow", "TestSupport"]),
        .testTarget(name: "HubStyleTests", dependencies: ["HubStyle", "TestSupport"]),
        .testTarget(name: "HubKitTests", dependencies: ["HubKit", "HubStyle", "NotchShell", "TestSupport"]),
        .testTarget(name: "AgentsFeatureTests", dependencies: ["AgentsFeature", "TestSupport", "VisibleText"]),
        .testTarget(name: "LoadCoreTests", dependencies: ["LoadCore"]),
        .testTarget(name: "MacLoadTests", dependencies: ["MacLoad", "LoadCore", "TestSupport"]),
        .testTarget(name: "LoadFeatureTests", dependencies: ["LoadFeature", "LoadCore", "MacLoad", "TestSupport"]),
        .testTarget(name: "LimitsTests", dependencies: ["Limits"]),
        .testTarget(name: "LimitSourcesTests", dependencies: [
            "Limits", "Programs", "ClaudeLimits", "CodexLimits", "AntigravityLimits", "TestSupport",
        ]),
        .testTarget(name: "CodeHostsTests", dependencies: ["CodeHosts"]),
        .testTarget(name: "CodeSourcesTests", dependencies: [
            "CodeHosts", "HostPrograms", "Programs", "GitHubCode", "GitLabCode", "MacNews", "TestSupport",
        ]),
        .testTarget(name: "CodeFeatureTests", dependencies: ["CodeFeature", "CodeHosts", "HubKit", "HubStyle", "NotchShell", "TestSupport"]),
        .testTarget(name: "LimitsFeatureTests", dependencies: ["LimitsFeature", "Limits", "HubKit", "NotchShell", "TestSupport"]),
    ]
)
