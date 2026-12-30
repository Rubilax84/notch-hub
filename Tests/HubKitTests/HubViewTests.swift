import AppKit
@testable import HubKit
import HubStyle
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

/// The tiles and pages in the real shell, on displays that are not there.
@MainActor @Suite(.serialized, .timeLimit(.minutes(1)))
struct HubViewTests {
    private final class Log {
        var pressed = 0
        var sizes: [String: CGRect] = [:]
        var attention: Attention?
        var urgency = Glance.Urgency.ongoing
        var isGone = false, isLate = false
    }

    private nonisolated static let notch = CGRect(x: -19336.5, y: -19050, width: 185, height: 32)
    private let screens = [
        Screen(id: 9, frame: CGRect(x: -20000, y: -20000, width: 1512, height: 982), camera: .notch(notch)),
        Screen(id: 10, frame: CGRect(x: -17000, y: -20000, width: 1920, height: 1080)),
    ]
    private let log = Log(), changes = ModuleChanges()

    private func tile(_ id: String, _ width: ModuleTile.Width, height: CGFloat, opensPage: Bool = true) -> ModuleTile {
        ModuleTile(id: id, width: width, tint: Tint(.blue, .purple), opensPage: opensPage, label: { "All of \(id)" }) { [log] _ in
            VStack {
                Button("Press \(id)") { log.pressed += 1 }.buttonStyle(PillButtonStyle())
                Spacer(minLength: 0)
            }
            .frame(minHeight: height, maxHeight: .infinity)
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { log.sizes[id] = $0 }
        }
    }

    private func shell(_ tiles: [ModuleTile], late: ModuleTile? = nil) -> NotchShell<AnyView> {
        let module = HubModule(
            id: .init("m"), name: "Module", changes: changes, run: {},
            glance: { [log] in Glance(urgency: log.urgency, symbol: "circle", color: .blue, label: "Busy") },
            section: ModuleSection(tiles: { [log] in log.isGone ? [] : tiles + (log.isLate ? [late].compactMap(\.self) : []) }) { dismiss in Button("Close it", action: dismiss).frame(height: 80) },
            attention: ModuleAttention(current: { [log] in log.attention }) { _ in Text("Asked").frame(height: 60) }
        )
        let hub = ModuleHub([module]), middle = CGPoint(x: screens[0].frame.midX, y: screens[0].frame.midY)
        let shell = NotchShell(
            signal: hub.signal, surroundings: Surroundings(screens: { [screens] in screens }, pointer: { middle }, announce: { _ in }), onClose: { hub.seen() }
        ) { page, dismiss in AnyView(HubView(hub: hub, page: page, dismiss: dismiss)) }
        shell.arrange()
        hub.start { shell.show($0) }
        return shell
    }

    private func panel(_ shell: NotchShell<AnyView>, _ id: Screen.ID = 9) throws -> NotchPanel { try #require(shell.surfaces[id]?.panel) }
    private func words(_ shell: NotchShell<AnyView>, _ id: Screen.ID = 9) -> [String] { shell.surfaces[id]?.panel.map { AccessibleTree($0).words } ?? [] }
    private func hasButton(_ title: String, _ shell: NotchShell<AnyView>) -> Bool {
        shell.surfaces[9]?.panel.map { AccessibleTree($0).button(title) != nil } ?? false
    }
    private func end(_ shell: NotchShell<AnyView>) { shell.surfaces.values.forEach { $0.remove() } }

    private func press(_ title: String, _ panel: NSPanel) async throws {
        #expect(await eventually { AccessibleTree(panel).button(title) != nil }, "no button \(title)")
        AccessibleTree(panel).button(title)?.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
        try await Task.sleep(for: .milliseconds(20))
    }

    /// `offset` counts from the upper left of what is drawn in the tile.
    private func click(_ id: String, _ offset: CGPoint, _ panel: NSPanel) async throws {
        let frame = try #require(log.sizes[id])
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let point = CGPoint(x: frame.minX + offset.x, y: panel.frame.height - frame.minY - offset.y)
            let event = NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
            )
            event.map(panel.sendEvent)
            try await Task.sleep(for: .milliseconds(60))
        }
    }

    private func open(_ shell: NotchShell<AnyView>, _ id: Screen.ID = 9) async throws {
        shell.surfaces[id]?.handle(.clicked)
        try await Task.sleep(for: .milliseconds(700))
    }

    @Test func aTileIsOneButtonAndTheButtonsInItWorkByThemselves() async throws {
        let shell = shell([tile("big", .full, height: 100), tile("still", .full, height: 60, opensPage: false)])
        defer { end(shell) }
        try await open(shell)
        let panel = try panel(shell), width = try #require(log.sizes["big"]).width
        let all = AccessibleTree(panel)
        #expect(all.button("All of big") != nil && all.button("Press big") != nil)
        #expect(all.button("All of still") == nil && all.button("Press still") != nil, "one that leads nowhere is no button")

        try await click("big", CGPoint(x: width / 2, y: 12), panel)
        #expect(log.pressed == 1 && words(shell).contains("Notch Hub"), "the button in it does not open the page")
        try await press("Press big", panel)
        #expect(await eventually { log.pressed == 2 }, "and neither does VoiceOver at that button")
        #expect(words(shell).contains("Notch Hub"))
        try await click("still", CGPoint(x: 20, y: 50), panel)
        #expect(words(shell).contains("Notch Hub"))
        try await click("big", CGPoint(x: 20, y: 80), panel)
        #expect(await eventually { words(shell).contains("Module") && !words(shell).contains("Notch Hub") })
        #expect(log.pressed == 2 && AccessibleTree(panel).button("Close it") != nil && AccessibleTree(panel).button("Back") != nil)
    }

    /// VoiceOver goes through a tile, its own button first, and only then to the next.
    @Test func whatStandsOnATileIsReadWithIt() async throws {
        let shell = shell([tile("one", .full, height: 60), tile("two", .full, height: 60)])
        defer { end(shell) }
        try await open(shell)
        let read = words(shell).filter { $0.hasSuffix("one") || $0.hasSuffix("two") }
        #expect(read == ["All of one", "Press one", "All of two", "Press two"], "\(read)")
    }

    @Test func backLeadsToTheOverviewAndSoDoesEscape() async throws {
        let shell = shell([tile("a", .full, height: 60)])
        defer { end(shell) }
        try await open(shell)
        let panel = try panel(shell)
        #expect(AccessibleTree(panel).button("Back") == nil)
        try await press("All of a", panel)
        try await press("Back", panel)
        #expect(await eventually { words(shell).contains("Notch Hub") && !words(shell).contains("Module") })
        try await press("All of a", panel)
        #expect(await eventually { AccessibleTree(panel).button("Back") != nil })
        let escape = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber, context: nil,
            characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}", isARepeat: false, keyCode: 53
        ))
        #expect(panel.performKeyEquivalent(with: escape))
        #expect(await eventually { words(shell).contains("Notch Hub") && !words(shell).contains("Module") })
        #expect(shell.surfaces[9]?.model.mode == .pinned, "the hub stays open")
    }

    @Test func thePageCanCloseTheHubWhichThenBeginsWithTheOverview() async throws {
        let shell = shell([tile("a", .full, height: 60)])
        defer { end(shell) }
        try await open(shell)
        try await press("All of a", try panel(shell))
        try await press("Close it", try panel(shell))
        #expect(shell.surfaces[9]?.model.mode == .collapsed)
        try await Task.sleep(for: .milliseconds(700))
        try await open(shell)
        #expect(words(shell).contains("Notch Hub") && !words(shell).contains("Module"))
    }

    @Test func attentionGoesBeforeAPageAndLeadsBackToIt() async throws {
        let shell = shell([tile("a", .full, height: 60)])
        defer { end(shell) }
        try await open(shell)
        try await press("All of a", try panel(shell))
        #expect(await eventually { words(shell).contains("Module") })
        log.attention = Attention(id: UUID(), title: "Permission", announcement: "Someone asks")
        changes.tell()
        #expect(await eventually { words(shell).contains("Asked") && !words(shell).contains("Module") })
        #expect(words(shell).contains("Permission") && !hasButton("Back", shell))
        log.attention = nil
        changes.tell()
        #expect(await eventually { words(shell).contains("Module") && hasButton("Close it", shell) })
    }

    @Test func attentionOverTheOverviewLeadsBackToTheOverview() async throws {
        let shell = shell([tile("a", .full, height: 60)])
        defer { end(shell) }
        try await open(shell)
        log.attention = Attention(id: UUID(), title: "Permission", announcement: "Someone asks")
        changes.tell()
        #expect(await eventually { words(shell).contains("Permission") })
        log.attention = nil
        changes.tell()
        #expect(await eventually { words(shell).contains("Notch Hub") && hasButton("All of a", shell) })
    }

    @Test func eachDisplayHasItsOwnPage() async throws {
        let shell = shell([tile("a", .full, height: 60)])
        defer { end(shell) }
        try await open(shell)
        try await open(shell, 10)
        try await press("All of a", try panel(shell, 10))
        #expect(await eventually { words(shell, 10).contains("Module") })
        #expect(words(shell).contains("Notch Hub") && !words(shell).contains("Module"))
    }

    @Test func aModuleThatVanishesLeavesNothingButTheHub() async throws {
        let shell = shell([tile("a", .full, height: 60)])
        defer { end(shell) }
        try await open(shell)
        try await press("All of a", try panel(shell))
        #expect(await eventually { words(shell).contains("Module") })
        log.isGone = true
        changes.tell()
        #expect(await eventually { words(shell).contains { $0.contains("Nothing is going on") && $0.contains("shows here") } && words(shell).contains("Notch Hub") && !words(shell).contains("Module") })
    }

    /// Also when a tile comes while the hub is still opening.
    @Test func aTallOverviewBeginsAtItsTop() async throws {
        let shell = shell((0..<14).map { tile("\($0)", .full, height: 80) }, late: tile("late", .full, height: 200))
        defer { end(shell) }
        shell.surfaces[9]?.handle(.clicked)
        try await Task.sleep(for: .milliseconds(60))
        log.isLate = true
        changes.tell()
        func scroller(_ view: NSView) -> NSScrollView? { view as? NSScrollView ?? view.subviews.lazy.compactMap(scroller).first }
        let scroll = try #require(try panel(shell).contentView.flatMap(scroller))
        try await Task.sleep(for: .milliseconds(1200))
        #expect(scroll.contentView.bounds.minY == 0)
        #expect((scroll.documentView?.frame.height ?? 0) > 1300)
        #expect(shell.surfaces[9]?.model.drawnSize.height == SurfaceLayout.tallest)
    }

    @Test func halvesStandBesideEachOtherAsTallAsTheTallerOne() async throws {
        let shell = shell([tile("top", .full, height: 40), tile("left", .half, height: 50), tile("right", .half, height: 90), tile("alone", .half, height: 40)])
        defer { end(shell) }
        try await open(shell)
        #expect(await eventually { log.sizes.count == 4 })
        let sizes = log.sizes, whole = SurfaceLayout.openWidth - 2 * HubLayout.margin
        let top = try #require(sizes["top"]), left = try #require(sizes["left"]), right = try #require(sizes["right"]), alone = try #require(sizes["alone"])
        #expect(top.width == whole && alone.width == whole && left.width == (whole - 6) / 2 && right.width == left.width)
        #expect(left.height == right.height && right.height >= 90 && left.minY == right.minY)
        #expect(right.minX - left.maxX == 6 && alone.minY - left.maxY == 6 && top.minY - alone.maxY == 6, "halves stand above the rest")
    }

    /// The line between them has the same room above and below.
    @Test func alertsStandApartFromTheRest() async throws {
        log.urgency = .warning
        let shell = shell([tile("left", .half, height: 50), tile("right", .half, height: 50), tile("first", .full, height: 40), tile("second", .full, height: 40)])
        defer { end(shell) }
        try await open(shell)
        #expect(await eventually { log.sizes.count == 4 })
        let first = try #require(log.sizes["first"]), second = try #require(log.sizes["second"]), left = try #require(log.sizes["left"])
        #expect(second.minY - first.maxY == 6 && left.minY - second.maxY == 6 + 7 + 6)
    }

    @Test func alertsAloneNeedNoLine() async throws {
        log.urgency = .waiting
        let shell = shell([tile("first", .full, height: 40), tile("second", .full, height: 40)])
        defer { end(shell) }
        try await open(shell)
        #expect(await eventually { log.sizes.count == 2 })
        let first = try #require(log.sizes["first"]), second = try #require(log.sizes["second"])
        #expect(second.minY - first.maxY == 6)
        #expect(await eventually { shell.surfaces[9]?.model.drawnSize.height == second.maxY + HubLayout.margin }, "nothing stands below the last")
    }
}
