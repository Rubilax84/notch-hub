import AppKit
import HubKit
@testable import Limits
@testable import LimitsFeature
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

/// Pictures to look at, not a check: NOTCH_PICTURES=<folder> swift test --filter LimitPictures
@MainActor @Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["NOTCH_PICTURES"] != nil))
struct LimitPictures {
    private static let kinds: [String: [LimitReading]] = [
        "asking": [], "none": [],
        "one": [Desk.reading("Claude", nil, Desk.window(37, in: 1.5), Desk.window(59, 10_080, in: 40), Desk.window(11, 10_080, in: 40, models: "Fable"))],
        "three": [
            Desk.reading("Claude", nil, Desk.window(37, in: 1.5), Desk.window(59, 10_080, in: 40)),
            Desk.reading("Claude", "work", Desk.window(0, in: 5), Desk.window(41, 10_080, in: 84)),
            Desk.reading("Codex", nil, Desk.window(12, in: 4), Desk.window(2, 10_080, in: 160)),
            Desk.reading("Antigravity", nil, Desk.window(25, in: 3, models: "Gemini"), Desk.window(4, 10_080, in: 160, models: "Gemini")),
        ],
        "mute": [Desk.reading("Codex", nil, Desk.window(2, 10_080, in: 160))],
        "mutes": [
            Desk.reading("Codex", nil, Desk.window(2, 10_080, in: 160)), Desk.reading("Antigravity", nil, Desk.window(25, in: 3)),
        ],
        "two": [Desk.reading("Claude", nil, Desk.window(37, in: 1.5), Desk.window(59, 10_080, in: 40)), Desk.reading("Codex", nil, Desk.window(12, in: 4))],
        "many": (0..<6).map { Desk.reading("Agent \($0)", nil, Desk.window(Double(90 - $0 * 15), in: 1.5), Desk.window(20, 10_080, in: 40)) },
        "near": [
            Desk.reading("Claude", nil, Desk.window(37, in: 1.5), Desk.window(95, 10_080, in: 40)),
            Desk.reading("Claude", "work", Desk.window(100, in: 2.2), Desk.window(41, 10_080, in: 84)),
            Desk.reading("Antigravity", nil, Desk.window(91, in: 3, models: "Claude and GPT"), Desk.window(4, 10_080, in: 160, models: "Gemini")),
        ],
        "old": [
            Desk.reading("Claude", "a-client-with-a-long-name", Desk.window(37, in: 1.5), Desk.window(59, 10_080, in: 40), ago: 20),
            Desk.reading("Codex", nil, Desk.window(62, 10_080, in: 160), ago: 180),
            Desk.reading("Claude", "work", Desk.window(20, in: 2), ago: nil),
            Desk.reading("Antigravity", "a-client-with-a-long-name", Desk.window(12, in: 2), Desk.window(96, 10_080, in: 40, models: "Fable"), ago: 90),
        ],
    ]

    @Test(arguments: ["asking", "none", "mute", "mutes", "one", "two", "three", "near", "old", "many"], [false, true])
    func limits(kind: String, isContrast: Bool) async throws {
        let desk = Desk()
        // The rows measure their age by the real clock, so the invented one is moved to it.
        let shift = Date.now.timeIntervalSince(Desk.start)
        desk.now = .now
        desk.agents.say(Self.kinds[kind]!.map { reading in
            LimitReading(owner: reading.owner, windows: reading.windows.map {
                LimitWindow(minutes: $0.minutes, models: $0.models, percent: Double($0.percent), resets: $0.resets.map { $0 + shift })!
            }, asOf: reading.asOf.map { $0 + shift })
        })
        if kind.hasPrefix("mute") { desk.agents.fail(LimitOwner(agent: "Claude")) }
        desk.agents.hold(kind == "asking")
        let shell = desk.shell(isContrast: isContrast)
        #expect(await eventually { desk.store.hasSource })
        shell.surfaces.values.forEach { $0.handle(.clicked) }
        if kind != "asking" { #expect(await eventually { desk.store.phase == .answered }) }
        try await draw(kind + (isContrast ? "-contrast" : ""), shell)
        for surface in shell.surfaces.values {
            let tile = surface.panel.flatMap { AccessibleTree($0).elements.first { ($0.value(forKey: "accessibilityLabel") as? String)?.hasPrefix("Limits.") == true } }
            tile?.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
        }
        try await draw(kind + "-page" + (isContrast ? "-contrast" : ""), shell)
        shell.surfaces.values.forEach { $0.remove() }
        guard kind == "near", !isContrast else { return }
        let closed = desk.shell()
        try await draw("near-closed", closed)
        closed.surfaces.values.forEach { $0.remove() }
    }

    private func draw(_ name: String, _ shell: NotchShell<AnyView>) async throws {
        let folder = URL(filePath: ProcessInfo.processInfo.environment["NOTCH_PICTURES"]!)
        try await Task.sleep(for: .milliseconds(900))
        for (id, surface) in shell.surfaces {
            guard let content = surface.panel?.contentView, let bitmap = content.bitmapImageRepForCachingDisplay(in: content.bounds) else { continue }
            content.cacheDisplay(in: content.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "\(name)-\(id == 9 ? "notch" : "capsule").png"))
        }
    }
}
