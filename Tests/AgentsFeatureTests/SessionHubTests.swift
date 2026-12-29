@testable import AgentsFeature
import AppKit
import Core
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

/// The tiles and the page of the sessions in the real shell, on a display that is not there.
@MainActor @Suite(.serialized, .timeLimit(.minutes(1)))
struct SessionHubTests {
    private let desk = Desk()
    private let began = Date.now - 310
    private let screen = Screen(id: 9, frame: CGRect(x: -20000, y: -20000, width: 1512, height: 982), camera: .notch(CGRect(x: -19336.5, y: -19050, width: 185, height: 32)))
    private final class Log { var opened: [String] = []; var works = true }
    private let log = Log()

    private func session(_ name: String, _ activity: Session.Activity) -> Session {
        Session(id: SessionID(source: .test, value: name), name: name, folder: URL(filePath: "/work/shop"), activity: activity, since: began, processID: 1)
    }

    private func open(_ sessions: [Session]) async throws -> (shell: NotchShell<AnyView>, panel: NotchPanel) {
        await desk.sessions.follow(ListSource(lists: [sessions]))
        let shell = desk.shell(Surroundings(screens: { [screen] in [screen] }, pointer: { .zero }, announce: { _ in })) { [log] in
            log.opened.append($0.name)
            return log.works
        }
        shell.arrange()
        shell.surfaces[9]?.handle(.clicked)
        return (shell, try #require(shell.surfaces[9]?.panel))
    }

    private func press(_ title: String, _ panel: NSPanel) async {
        #expect(await eventually { AccessibleTree(panel).button(title) != nil }, "no button \(title)")
        AccessibleTree(panel).button(title)?.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
    }

    private func words(_ panel: NSPanel, _ part: String) -> Bool { AccessibleTree(panel).words.contains { $0.contains(part) } }

    @Test func openShowsTheSessionAndClosesTheHubOnlyIfThatWorked() async throws {
        let (shell, panel) = try await open([session("Checkout", .waiting), session("Landing", .working)])
        defer { shell.surfaces.values.forEach { $0.remove() } }
        log.works = false
        await press("Open Checkout", panel)
        #expect(await eventually { log.opened == ["Checkout"] })
        #expect(shell.surfaces[9]?.model.mode == .pinned)
        #expect(await eventually { words(panel, "Checkout has no window to open") && AccessibleTree(panel).button("Open Checkout") == nil }, "said, and not offered again")
        log.works = true
        await press("Landing, shop, Working, 5 min", panel)
        #expect(await eventually { log.opened == ["Checkout", "Landing"] && shell.surfaces[9]?.model.mode == .collapsed })
    }

    @Test func theLineOfTheIdleOnesLeadsToThem() async throws {
        let (shell, panel) = try await open([session("One", .idle), session("Two", .idle)])
        defer { shell.surfaces.values.forEach { $0.remove() } }
        #expect(await eventually { words(panel, "2 idle sessions") } && !words(panel, "One"))
        #expect(shell.surfaces[9]?.model.signal.glance == nil, "the closed notch says nothing of them")
        await press("2 idle sessions", panel)
        #expect(await eventually { words(panel, "One, ") && words(panel, "Two, ") })
    }

    @Test func thePageHasEverySession() async throws {
        let names = (1...6).map { "Session \($0)" }
        let (shell, panel) = try await open(names.map { session($0, .working) } + [session("Asks", .waiting)])
        defer { shell.surfaces.values.forEach { $0.remove() } }
        #expect(await eventually { words(panel, "Session 3") && words(panel, "Sessions, 3 more") })
        #expect(!words(panel, "Session 5"))
        await press("Sessions, 3 more", panel)
        #expect(await eventually { words(panel, "Back") && (names + ["Asks"]).allSatisfy { words(panel, $0) } })
        await press("Session 6, shop, Working, 5 min", panel)
        #expect(await eventually { log.opened == ["Session 6"] && shell.surfaces[9]?.model.mode == .collapsed })
    }

    /// Nobody has so many, but the time went up with their square: a hundred must not be felt.
    @Test func aPageOfAThousandOpensAtOnce() async throws {
        let (shell, panel) = try await open((1...1000).map { session("Session \($0)", .working) } + [session("Asks", .waiting)])
        defer { shell.surfaces.values.forEach { $0.remove() } }
        let began = ContinuousClock.now
        await press("Sessions, 997 more", panel)
        #expect(await eventually { AccessibleTree(panel).button("Back") != nil && words(panel, "Session 1,") && !words(panel, "Session 999,") })
        #expect(began.duration(to: .now) < .seconds(3))
        try await Task.sleep(for: .milliseconds(900))
        let tallest = try #require(shell.surfaces[9]).model.layout.openHeightLimit
        #expect(try #require(shell.surfaces[9]).model.drawnSize.height == tallest, "it scrolls")
        panel.scrollToEnd()
        #expect(await eventually { words(panel, "Session 999,") }, "down to the last by name")
    }

    @Test func aBackgroundSessionIsShownOnlyWhenAskedForOrWhenItWaits() async {
        func background(_ name: String, _ activity: Session.Activity) -> Session {
            Session(id: SessionID(source: .test, value: name), name: name, folder: URL(filePath: "/"), activity: activity, since: began, processID: 1, isBackground: true)
        }
        var changes = 0
        let store = AgentsStore { changes += 1 }
        await store.follow(ListSource(lists: [[session("mine", .working), background("job", .working), background("asks", .waiting)]]))
        #expect(store.rows.map(\.session.name) == ["asks", "mine"])
        #expect(store.session(SessionID(source: .test, value: "job")) != nil) // the card of its request still knows it
        #expect(changes == 1)
        store.showsBackground = true
        #expect(Set(store.rows.map(\.session.name)) == ["asks", "mine", "job"] && changes == 2)
        store.showsBackground = true
        #expect(changes == 2)
    }
}
