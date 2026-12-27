import AppKit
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

    @Test(arguments: ["calm", "awaited", "choking", "choking-closed", "unfolded", "hottest-unfolded", "public-only", "public-only-unfolded"])
    func section(kind: String) async throws {
        let bench = Bench(), middle = CGPoint(x: inner.frame.midX, y: inner.frame.midY), inner = inner
        let shell = bench.shell(Surroundings(screens: { [inner] }, pointer: { middle }, announce: { _ in }))
        shell.arrange()
        defer { shell.surfaces.values.forEach { $0.remove() } }
        while bench.strain.told.listening == 0 { try await Task.sleep(for: .milliseconds(5)) }
        if kind.hasPrefix("choking") {
            bench.strain.told.say(StrainSigns(load: 4))
            while bench.waits.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
            bench.pass(20)
            bench.wake()
        }
        if kind != "choking-closed" {
            shell.surfaces[inner.id]?.handle(.clicked)
            while bench.load.told.listening == 0 { try await Task.sleep(for: .milliseconds(5)) }
            var sample: LoadSample = kind.hasPrefix("public") ? .publicOnly : kind == "choking" ? .choking : .working
            if kind.hasPrefix("hottest") {
                sample.temperature = .known(Temperature(celsius: 82, place: .hottestSensor))
                sample.fans = .known([2501, 2480])
            }
            for second in 0..<(kind == "awaited" ? 0 : 55) {
                sample.processor = .known(kind == "choking" ? min(Double(second) / 20, 1) : 0.35 + 0.2 * sin(Double(second) / 3) + (second == 30 ? 0.4 : 0))
                bench.load.told.say(sample)
                try await Task.sleep(for: .milliseconds(8))
                bench.pass(second == 14 ? 5 : 1)
            }
        }
        try await Task.sleep(for: .milliseconds(900))
        let panel = try #require(shell.surfaces[inner.id]?.panel)
        if kind.hasSuffix("unfolded") {
            press("Mac load", in: panel)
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

    private func press(_ title: String, in panel: NSPanel) {
        AccessibleTree(panel).button(title)?.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
    }
}
