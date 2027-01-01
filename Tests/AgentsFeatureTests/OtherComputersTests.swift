@testable import AgentsFeature
import AppKit
import Core
@testable import HubKit
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

/// Sessions of servers beside those of this Mac.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct OtherComputersTests {
    private static let began = Date.now
    private static let long = "dev." + String(repeating: "a", count: 240) + ".example"
    private let server = AgentSource(name: "Claude", computer: "dev-vm"), other = AgentSource(name: "Claude", computer: "build-vm")

    private func session(_ source: AgentSource, _ activity: Session.Activity = .working, name: String = "Checkout", folder: String = "/home/dev/shop") -> Session {
        Session(id: SessionID(source: source, value: "a"), name: name, folder: URL(filePath: folder), activity: activity, since: Self.began, processID: 1)
    }

    private func store(_ sessions: Session...) async -> AgentsStore {
        let store = AgentsStore {}
        for session in sessions { await store.follow(ListSource(lists: [[session]], source: session.id.source)) }
        return store
    }

    @Test func eachRowSaysWhichComputerItIsOn() async {
        let one = await store(session(.test), session(server), session(other))
        #expect(one.rows.map(\.place) == ["shop", "shop · build-vm", "shop · dev-vm"], "one agent on three computers")
        let several = await store(session(server), session(AgentSource(name: "Codex")))
        #expect(Set(several.rows.map(\.place)) == ["shop · Claude on dev-vm", "shop · Codex"])
        #expect(await store(session(server)).rows.map(\.place) == ["shop · dev-vm"], "alone in the list too")
    }

    @Test func twoOfOneIdAreTwo() async {
        let rows = await store(session(server, .waiting), session(other, .waiting)).rows
        let tiles = SessionTiles(rows).tiles(notes: [], clear: { _ in }) { _, _ in }
        #expect(Set(rows.map(\.id)).count == 2 && Set(tiles.map(\.id)).count == 2)
        #expect(tiles.map { $0.label() } == ["Checkout, Claude on build-vm is waiting for you, shop", "Checkout, Claude on dev-vm is waiting for you, shop"])
        #expect(Glance(rows: Array(rows.prefix(1)))?.note?.id != Glance(rows: Array(rows.suffix(1)))?.note?.id)
        #expect(Glance(rows: Array(rows.suffix(1)))?.note?.state == "Waiting")
        let ended = [server, other].map { SessionRow(session: session($0, .idle), isFinished: true) }
        #expect(Set(ended.map { Glance(rows: [$0])?.note?.id }).count == 2)
    }

    @Test func whatDoesNotWorkSaysWhere() async {
        let store = AgentsStore {}
        for source in [server, .test, other] { await store.follow(ListSource([.failing(.unreadable)], source: source)) }
        #expect(store.notes(isAnsweringOff: false).map(\.words) == ["Claude’s sessions cannot be read", "Claude on build-vm’s sessions cannot be read", "Claude on dev-vm’s sessions cannot be read"])
    }

    @Test func oneThatIsTurnedOffIsGoneAndTheOthersStay() async {
        var changes = 0
        let store = AgentsStore { changes += 1 }
        await store.follow(ListSource(lists: [[session(server)]], source: server))
        await store.follow(ListSource([.failing(.noAccess, showing: [session(other)])], source: other))
        changes = 0
        store.forget(other)
        #expect(store.rows.map(\.session.id.source) == [server] && store.failures.isEmpty && changes == 1)
        store.forget(server)
        #expect(store.rows.isEmpty)
    }

    @Test func aLongNameIsCutInTheMiddle() {
        func called(_ name: String) -> String { AgentSource(name: "Claude", computer: name).called }
        #expect(called(Self.long) == "Claude on dev.aaaaaaaa…aaa.example")
        #expect(called(String(repeating: "b", count: 24)).hasSuffix(String(repeating: "b", count: 24)) && called(String(repeating: "b", count: 25)).contains("…"))
        #expect(AgentSource(name: "Claude", computer: Self.long).key == "Claude@\(Self.long)", "cut or not, no two are taken for one")
    }

    @Test(arguments: [
        (CardFace.Kind.request(deadline: .now), "Claude on dev-vm asks to use Bash", String?.none), (.sending(deadline: .now), "Claude on dev-vm asks to use Bash", nil),
        (.notice(.checkInAgent), "Claude on dev-vm asked to use Bash", "The session went on without an answer from here. Check in Claude on dev-vm."),
        (.notice(.needsMoreThanYesOrNo), "Claude on dev-vm has a question for you", "It takes more than a yes or a no. Answer in Claude on dev-vm."),
        (.unconfirmed(isCertain: false), "Claude on dev-vm asked to use Bash", "The answer may not have arrived. Check in Claude on dev-vm."),
    ])
    func aCardSaysWhereItAsks(kind: CardFace.Kind, title: String, explanation: String?) {
        let face = CardFace(id: RequestID(), request: PermissionRequest(source: server, sessionID: "a", folder: nil, tool: "Bash", parts: []), kind: kind)
        #expect(face.title == title && face.explanation == explanation && face.announcement.contains("Claude on dev-vm"))
        #expect(!face.heading.contains("dev-vm"), "there is no room beside the camera")
        let unnamed = CardFace(id: RequestID(), request: PermissionRequest(source: server, sessionID: nil, folder: nil, tool: nil, parts: []), kind: .request(deadline: .now))
        #expect(unnamed.title == "Claude on dev-vm asks for permission")
    }

    // MARK: As VoiceOver finds it

    private let screen = Screen(id: 9, frame: CGRect(x: -20000, y: -20000, width: 1512, height: 982), camera: .notch(CGRect(x: -19336.5, y: -19050, width: 185, height: 32)))

    private func shell(_ desk: Desk) -> NotchShell<AnyView> {
        let shell = desk.shell(Surroundings(screens: { [screen] }, pointer: { CGPoint(x: -19244, y: -19034) }, announce: { _ in }))
        shell.arrange()
        return shell
    }

    @Test func whatIsElsewhereIsNoButton() async throws {
        let desk = Desk(), shell = shell(desk)
        defer { shell.surfaces.values.forEach { $0.remove() } }
        for (source, activity, name) in [(.test, .waiting, "Here"), (.test, .working, "Near"), (server, .waiting, "There"), (other, .working, "Far")] as [(AgentSource, Session.Activity, String)] {
            let mine = Session(id: SessionID(source: source, value: name), name: name, folder: URL(filePath: "/shop"), activity: activity, since: .now, processID: 1)
            await desk.sessions.follow(ListSource(lists: [desk.sessions.rows.map(\.session).filter { $0.id.source == source } + [mine]], source: source))
        }
        let surface = try #require(shell.surfaces[9]), panel = try #require(surface.panel)
        surface.handle(.clicked)
        #expect(await eventually { AccessibleTree(panel).button("Open Here") != nil })
        let tree = AccessibleTree(panel)
        #expect(tree.button("Open There") == nil)
        #expect(tree.button("Near, shop, Working, Just now") != nil)
        #expect(tree.words.contains("Far, shop · build-vm, Working, Just now") && tree.button("Far, shop · build-vm, Working, Just now") == nil)
    }

    @Test func aNoticeFromElsewhereOffersNothingToOpen() async throws {
        for (source, isOpenable) in [(AgentSource.test, true), (server, false)] {
            let desk = Desk(), shell = shell(desk)
            defer { shell.surfaces.values.forEach { $0.remove() } }
            await desk.sessions.follow(ListSource(lists: [[Session(id: SessionID(source: source, value: "s"), name: "Checkout", folder: URL(filePath: "/shop"), activity: .waiting, since: .now, processID: 1)]], source: source))
            await desk.ask(obstacle: .needsMoreThanYesOrNo, source: source)
            let panel = try #require(shell.surfaces[9]?.panel)
            #expect(await eventually { AccessibleTree(panel).button("Dismiss") != nil })
            #expect((AccessibleTree(panel).button("Open Session") != nil) == isOpenable)
        }
    }

    @Test func theWayBackIsNamedByTheAgent() async throws {
        let desk = Desk(), shell = shell(desk)
        defer { shell.surfaces.values.forEach { $0.remove() } }
        await desk.ask(source: AgentSource(name: "Claude", computer: Self.long))
        let panel = try #require(shell.surfaces[9]?.panel)
        #expect(await eventually { AccessibleTree(panel).button("Leave to Claude") != nil })
        #expect(AccessibleTree(panel).words.contains { $0.contains("Claude on dev.aaaaaaaa…aaa.example asks to use Bash") })
    }

    /// NOTCH_PICTURES=<folder>: the list with this Mac and two servers, and the card.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["NOTCH_PICTURES"] != nil), arguments: ["list", "mixed", "page", "names", "card", "card-long", "notice"])
    func pictures(kind: String) async throws {
        let desk = Desk(), shell = shell(desk), far = AgentSource(name: "Claude", computer: Self.long), isLong = kind == "names" || kind == "card-long"
        defer { shell.surfaces.values.forEach { $0.remove() } }
        let title = "New homepage in its own worktree, with a very long name"
        func add(_ source: AgentSource, _ all: (String, Session.Activity)...) async {
            let sessions = all.map { Session(id: SessionID(source: source, value: $0), name: $0, folder: URL(filePath: isLong ? "/home/dev/a-project-with-a-long-name-of-its-own" : "/home/dev/shop"), activity: $1, since: .now - 300, processID: 1) }
            await desk.sessions.follow(ListSource(lists: [sessions], source: source))
        }
        switch kind {
        case "list", "mixed", "page":
            await add(.test, ("Checkout tests", .working))
            await add(server, ("Slow query", .waiting), ("Import", .working))
            await add(other, ("Nightly build", .working))
            if kind != "list" { await add(AgentSource(name: "Codex"), ("Release notes", .working)) }
        case "names": await add(far, ("Short", .working), (title, .working), ("\(title) that waits", .waiting))
        case "card": await add(server, ("Slow query", .waiting)); await desk.ask(source: server)
        case "card-long": await desk.ask(tool: String(repeating: "mcp__server__tool", count: 3), source: far)
        default: await desk.ask(obstacle: .needsMoreThanYesOrNo, source: server)
        }
        let surface = try #require(shell.surfaces[9]), content = try #require(surface.panel?.contentView)
        surface.handle(.clicked)
        try await Task.sleep(for: .milliseconds(900))
        if kind == "page" {
            let tile = AccessibleTree(try #require(surface.panel)).button("Sessions, 1 more")
            _ = tile?.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
            try await Task.sleep(for: .milliseconds(900))
        }
        let bitmap = try #require(content.bitmapImageRepForCachingDisplay(in: content.bounds))
        content.cacheDisplay(in: content.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])?.write(to: URL(filePath: ProcessInfo.processInfo.environment["NOTCH_PICTURES"]!).appending(path: "hub-\(kind).png"))
    }
}
