import AppKit
import HubKit
import KeepAwake
import LoadCore
@testable import LoadFeature
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

private let environment = ProcessInfo.processInfo.environment
private let isOnDisplay = environment["NOTCH_DEMO"]?.hasPrefix("/") == true
private let pictureFolder = isOnDisplay ? environment["NOTCH_DEMO"] : environment["NOTCH_PICTURES"]

/// Pictures to look at, not a check: NOTCH_PICTURES=<folder> swift test --filter LoadPictures
/// Glass and the colours of the closed row cannot be seen in them. NOTCH_DEMO=<folder> shows the same on the real display for some
/// seconds and takes them there, of the test's own window only.
@MainActor @Suite(.serialized, .enabled(if: pictureFolder != nil))
struct LoadPictures {
    private let inner: Screen = {
        let outside = Screen(id: 9, frame: CGRect(x: -20000, y: -20000, width: 1512, height: 982), camera: .notch(CGRect(x: -19336.5, y: -19050, width: 185, height: 32)))
        return isOnDisplay ? NSScreen.screens.compactMap { Screen($0, windows: []) }.first { $0.camera != nil } ?? outside : outside
    }()

    /// What is chosen, whether an agent works, and the battery where the Mac runs on it.
    private nonisolated static let awake: [String: (choice: AwakeChoice, isAtWork: Bool?, battery: Int?)] = [
        "awake": (.always, false, nil), "awake-contrast": (.always, false, nil), "choking-awake": (.always, false, nil), "choking-half-awake": (.always, false, nil), "half-awake": (.always, false, nil), "nothing-half-awake": (.always, false, nil), "awake-page": (.always, false, nil), "awake-contrast-page": (.always, false, nil),
        "awake-agents-page": (.whileWorking, true, nil), "awake-no-agent": (.whileWorking, false, nil), "awake-no-agent-page": (.whileWorking, false, nil), "awake-no-sessions-page": (.whileWorking, nil, nil),
        "awake-low": (.always, true, 12), "awake-low-page": (.always, true, 12), "awake-refused-page": (.always, true, nil), "choking-awake-page": (.always, false, nil),
    ]
    private static let agents = WorkWords(
        choice: "While Agents Work", presence: "an agent is at work", absence: "No agent is at work", silence: "Needs Sessions, which is off in Settings"
    )

    /// So that the tile is as narrow as it mostly is.
    private var neighbour: HubModule {
        HubModule(id: .init("beside"), name: "Beside", changes: ModuleChanges(), run: {}, section: ModuleSection(tiles: { [ModuleTile(id: "a", width: .half, tint: .warning) { _ in Color.clear }] }))
    }

    @Test(arguments: ["calm", "awaited", "choking", "hot", "choking-closed", "page", "awaited-page", "choking-page", "hot-page", "low", "low-half", "low-page", "low-long-page", "low-unknown-page", "hottest-page", "full-page", "full-half", "steps-page", "public-only", "public-only-page", "nothing", "nothing-page"] + Array(awake.keys).sorted())
    func section(kind: String) async throws {
        let wish = Self.awake[kind], bench = Bench(work: FakeWork(wish.map(\.isAtWork) ?? false, words: Self.agents)), middle = CGPoint(x: inner.frame.midX, y: inner.frame.midY), inner = inner
        if let wish { bench.choice = wish.choice } // before the module is made
        let shell = bench.shell(Surroundings(screens: { [inner] }, pointer: { middle }, announce: { _ in }), isContrast: kind.contains("contrast"), beside: kind.contains("half") ? [neighbour] : [])
        if let battery = wish?.battery { bench.power.say(onMains: false, battery) }
        bench.blocker.refuses = kind.contains("refused")
        shell.arrange()
        defer { shell.surfaces.values.forEach { $0.remove() } }
        while bench.strain.told.listening == 0 { try await Task.sleep(for: .milliseconds(5)) }
        let isChoking = kind.hasPrefix("choking") || kind.hasPrefix("hot-") || kind == "hot" || kind.hasPrefix("low") || kind.hasPrefix("full")
        if isChoking {
            bench.strain.told.say(kind.hasPrefix("hot") ? StrainSigns(heat: .serious) : kind.hasPrefix("full") ? StrainSigns(memory: .critical) : kind.hasPrefix("low") ? StrainSigns(memory: .short) : StrainSigns(load: 4))
            while bench.waits.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
            bench.pass(20)
            bench.wake()
        }
        if kind != "choking-closed" {
            shell.surfaces[inner.id]?.handle(.clicked)
            while bench.load.told.listening == 0 { try await Task.sleep(for: .milliseconds(5)) }
            var sample: LoadSample = kind.hasPrefix("public") ? .publicOnly : kind.hasPrefix("nothing") ? LoadSample() : isChoking ? .choking : .working
            if kind.hasPrefix("hottest") {
                sample.temperature = .known(Temperature(celsius: 82, place: .hottestSensor))
                sample.fans = .known([Fan(turns: 2501, most: 6550), Fan(turns: 2480, most: 6550)])
            }
            if kind.hasPrefix("full") { sample.memory = .known(Memory(used: 31 << 30, total: 32 << 30, pressure: .critical)) }
            if kind.hasPrefix("steps") { (sample.temperature, sample.memory) = (.known(Temperature(celsius: 98, place: .processor)), .known(Memory(used: 26 << 30, total: 32 << 30, pressure: .short))) }
            if kind.hasPrefix("low-long") { sample.memoryHolder = .known(MemoryHolder(name: "An app with quite a long name of its own", project: "layer-with-a-long-name", bytes: 12 << 30)) }
            if kind.hasPrefix("low-unknown") { sample.memoryHolder = .missing }
            for second in 0..<(kind.hasPrefix("awaited") ? 0 : 55) {
                if !kind.hasPrefix("nothing") { sample.processor = .known(isChoking ? min(Double(second) / 20, 1) : 0.35 + 0.2 * sin(Double(second) / 3) + (second == 30 ? 0.4 : 0)) }
                bench.load.told.say(sample)
                try await Task.sleep(for: .milliseconds(8))
                bench.pass(second == 14 ? 5 : 1)
            }
        }
        try await Task.sleep(for: .milliseconds(900))
        let panel = try #require(shell.surfaces[inner.id]?.panel)
        if kind.hasSuffix("page") {
            AccessibleTree(panel).elements.first { ($0.value(forKey: "accessibilityRole") as? String) == "AXButton" && ($0.value(forKey: "accessibilityLabel") as? String)?.contains("Mac") == true }?
                .perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
            try await Task.sleep(for: .milliseconds(700))
        }
        try await take(panel, to: "\(try #require(pictureFolder))/\(kind).png")
    }

    private func take(_ panel: NSPanel, to file: String) async throws {
        guard isOnDisplay else {
            let content = try #require(panel.contentView), bitmap = try #require(content.bitmapImageRepForCachingDisplay(in: content.bounds))
            content.cacheDisplay(in: content.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])?.write(to: URL(filePath: file))
            return
        }
        let camera = Process()
        camera.executableURL = URL(filePath: "/usr/sbin/screencapture")
        camera.arguments = ["-x", "-o", "-l\(panel.windowNumber)", file]
        try camera.run()
        while camera.isRunning { try await Task.sleep(for: .milliseconds(10)) }
        #expect(camera.terminationStatus == 0)
    }
}
