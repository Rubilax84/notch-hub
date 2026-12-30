import Activities
import AgentLink
import AgentsFeature
import AppKit
import Core
import LinkFeature
import NotchShell
import RemoteHosts
import SwiftUI
import TestSupport
@testable import NotchHub
@testable import SettingsWindow
import Testing
import UpdateFeature

@MainActor
struct SettingsTests {
    private final class Item: LoginItem {
        var isEnabled = false
        func enable() { isEnabled = true }
        func disable() { isEnabled = false }
        func openSettings() {}
    }

    private struct Logins: AgentLinker {
        let isLinked: Bool
        var names: [String?] = [nil, "work"]
        var isOutdated = false, absent = AgentAbsence.missing
        func logins() async -> [AgentLogin] { names.map { AgentLogin(id: $0 ?? "usual", name: $0, isLinked: isLinked && $0 == nil && !isOutdated, isOutdated: isOutdated) } }
        func absence() -> AgentAbsence { absent }
        func link(_ id: String) async -> Bool { true }
        func unlink(_ id: String) async -> Bool { true }
    }

    private final class Updates: Updater {
        var looksByItself = true
        var checks = 0
        func start(tell: @escaping @MainActor (String?) -> Void) { tell("0.3.0") }
        func check() { checks += 1 }
    }

    @Test func theMenuBarLooksForAVersionWhereTheAppCan() throws {
        var looks = 0
        let items = try #require(MainMenu.make(update: { looks += 1 }) {}.items.first?.submenu?.items), look = try #require(items.first)
        #expect(items.map(\.title) == ["Check for Updates…", "", "Settings…", "", "Quit Notch Hub"])
        _ = NSApplication.shared.sendAction(try #require(look.action), to: look.target, from: look)
        #expect(looks == 1)
    }

    @Test func theMenuBarHasTheUsualKeys() throws {
        var opened = 0
        let bar = MainMenu.make { opened += 1 }, items = bar.items.flatMap { $0.submenu?.items ?? [] }
        #expect(items.filter { !$0.isSeparatorItem }.map { "\($0.title) \($0.keyEquivalent)" } == ["Settings… ,", "Quit Notch Hub q", "Close w"])
        #expect(items.allSatisfy { $0.isSeparatorItem || $0.keyEquivalentModifierMask == .command })
        let settings = try #require(items.first)
        _ = NSApplication.shared.sendAction(try #require(settings.action), to: settings.target, from: settings)
        #expect(opened == 1)
    }

    private func picture(of view: NSView, _ name: String) throws {
        guard let folder = ProcessInfo.processInfo.environment["NOTCH_PICTURES"] else { return }
        let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: picture)
        try picture.representation(using: .png, properties: [:])?.write(to: URL(filePath: folder).appending(path: "\(name).png"))
    }

    enum Kind: String, CaseIterable { case none, one, failed, unreached, many, off }

    @Test(arguments: Kind.allCases)
    func thePaneOfTheServersFitsItsWindow(kind: Kind) async throws {
        let desk = ServerDesk(), store = desk.store, connections = ServerConnections()
        func host(_ name: String) throws -> RemoteHost { try #require(RemoteHost(name)) }
        func add(_ name: String, _ failure: SetUpFailure? = nil) async throws {
            store.setUp(try host(name))
            await desk.installer.end(failure)
            _ = await eventually { store.steps[try! host(name)] != .settingUp }
        }
        var states: [RemoteHost: RemoteState] = [:]
        switch kind {
        case .none: break
        case .off: try await add("dev-vm"); try await add("build-vm", .without(["Codex"]))
        case .unreached:
            for (name, obstacle) in zip(["dev-vm", "build-vm", "my-mac", "test-vm"], [.unknownName, .refused, .closed, .noNetwork] as [Obstacle]) {
                try await add(name)
                states[try host(name)] = .unreachable(obstacle)
            }
        case .one: try await add("dev-vm"); states[devVM] = .connected
        case .failed:
            for (name, failure) in [("dev-vm", .noAgent), ("build-vm", .helper), ("test-vm", .without(["Codex"]))] as [(String, SetUpFailure)] { try await add(name, failure) }
            store.setUp(try host("new-vm"))
        case .many:
            let names = ["dev-vm", "dev@build-vm", "old-vm", "gone-vm", "off-vm", String(repeating: "a", count: 240) + ".example", "last-vm"]
            for (name, state) in zip(names, [.connected, .takenOver, .needsSettingUp, .unreachable(.unknownKey), .off, .connecting, .outdated] as [RemoteState]) {
                try await add(name)
                states[try host(name)] = state
            }
            store.turn(try host("off-vm"), on: false)
        }
        let running = Task { await connections.follow({ kind == .off ? [] : store.wanted }) { host, tell in
            tell(states[host] ?? .connecting)
            while !Task.isCancelled { try? await Task.sleep(for: .milliseconds(5)) }
        } }
        defer { running.cancel() }
        #expect(await eventually { connections.states.count == (kind == .off ? 0 : store.wanted.count) })
        let settings = SettingsWindow([.servers(store, connections, names: { kind == .none ? [] : [devVM, RemoteHost("test-vm")!] }) { kind != .off }], onLook: {}, leave: {})
        settings.prepare()
        let window = try #require(settings.window), view = try #require(window.contentView?.superview)
        try await Task.sleep(for: .milliseconds(400))
        #expect(window.contentLayoutRect.height > 80 && window.contentLayoutRect.height < 500, "\(window.contentLayoutRect.height)")
        try picture(of: view, "servers-\(kind)")
    }

    @Test(arguments: [("empty", "", 0), ("names", "", 3), ("chosen", "build-vm", 3), ("many", "ssh box", 12), ("long", String(repeating: "a", count: 255), 1), ("known", "dev-vm", 2)])
    func theSheetFitsWhatItSays(name: String, typed: String, count: Int) async throws {
        let desk = ServerDesk()
        if name == "known" { desk.store.setUp(devVM); await desk.installer.end() }
        let names = (["build-vm", "gpu-box", String(repeating: "long-", count: 40) + "vm"] + (0..<12).map { "node-\($0)" }).prefix(count).compactMap(RemoteHost.init)
        let view = NSHostingView(rootView: AddServerSheet(store: desk.store, known: names, typed: typed).background(.background))
        view.frame = CGRect(origin: .zero, size: view.fittingSize)
        let window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false) // a list draws only in one
        window.isReleasedWhenClosed = false
        window.contentView = view
        try await Task.sleep(for: .milliseconds(300))
        #expect(view.fittingSize.width == 440 && view.fittingSize.height < 560)
        try picture(of: view, "servers-sheet-\(name)")
    }

    /// What somebody reads who has just started the hub and sees nothing of it.
    @Test func generalSaysWhereTheHubIs() async throws {
        #expect(CapsuleRule.allCases.map { WayIn.words(hasNotch: true, $0) } == Array(repeating: "Rest the pointer on the notch to open the hub.", count: 4))
        #expect(CapsuleRule.allCases.map { WayIn.words(hasNotch: false, $0) } == [
            "The hub shows at the top of the display when something goes on.", "The hub shows at the top of the display when you are needed.", "Rest the pointer on the capsule to open the hub.",
            "No display here has a notch, so the hub is not shown and agents ask in their own windows.",
        ])
        let scratch = try ScratchSettings(), preferences = Preferences(scratch.defaults)
        var hasNotch = false
        let settings = SettingsWindow([.general(OpenAtLogin(Item(), stays: false), preferences, nil, hasNotch: { hasNotch }, version: nil)], onLook: {}, leave: {})
        settings.prepare()
        let window = try #require(settings.window)
        func says(_ words: String) -> Bool { AccessibleTree(window).words.contains { $0.contains(words) } }
        #expect(await eventually { says("when something goes on.") && says("Move Notch Hub to Applications first.") })
        preferences.capsule = .always
        #expect(await eventually { says("on the capsule to open") })
        hasNotch = true // the lid is opened
        NotificationCenter.default.post(name: Displays.change, object: nil)
        #expect(await eventually { says("on the notch to open") && !says("capsule to open") })
        withExtendedLifetime(scratch) {}
    }

    enum Agents: String, CaseIterable { case nowhere, missing, silent, vain, late, idle, untabbed, untabbedOff }

    @Test(arguments: Agents.allCases)
    func thePaneOfTheSessionsSaysHowItStandsWithEachAgent(kind: Agents) async throws {
        let scratch = try ScratchSettings(), preferences = Preferences(scratch.defaults)
        defer { withExtendedLifetime(scratch) {} }
        let codex = Logins(isLinked: false, names: kind == .missing || kind == .silent ? [] : [nil], absent: kind == .silent ? .silent : .missing)
        let connections = [
            AgentConnection(id: "claude", words: .claude, store: LinkStore(Logins(isLinked: true, names: kind == .missing ? [] : [nil]))),
            AgentConnection(id: "codex", words: .codex, store: LinkStore(codex)),
        ]
        for connection in connections { await connection.store.look() }
        if kind == .vain || kind == .late {
            connections[1].store.turn(connections[1].store.logins[0], on: true)
            #expect(await eventually { !connections[1].store.linkedLately.isEmpty })
        }
        let answering = Answering(preferences, gate: RequestEngine().gate, hasFailed: false)
        let running = RunningSessions(), sessions = AgentsStore {}
        if kind == .idle {
            for agent in ["Claude", "Codex"] { await sessions.follow(ListSource(lists: [[]], source: AgentSource(name: agent))) }
            running.sessions = sessions
        }
        answering.turn(on: kind != .vain)
        let tabs = TabAccess([FakeTabs([.untabbed, .untabbedOff].contains(kind) ? .refused : .given)]) { _ in 77 }
        await tabs.look()
        let settings = SettingsWindow([.sessions(preferences, answering, kind == .nowhere ? [] : connections, running, tabs) { kind != .untabbedOff }], onLook: {}, leave: {})
        settings.prepare()
        let window = try #require(settings.window), view = try #require(window.contentView?.superview)
        try await Task.sleep(for: .milliseconds(400))
        #expect(window.contentLayoutRect.height > 80 && window.contentLayoutRect.height < 500, "\(window.contentLayoutRect.height)")
        #expect(AccessibleTree(window).words.contains { $0.contains("cannot choose the tab in iTerm") } == (kind == .untabbed))
        try picture(of: view, "agents-\(kind)")
    }

    /// Pictures to look at, where asked for: `NOTCH_PICTURES=<folder>`.
    @Test(arguments: [0, 1, 2, 3], [true, false])
    func eachPaneFitsItsWindow(index: Int, isOn: Bool) async throws {
        let scratch = try ScratchSettings(), defaults = scratch.defaults
        defer { withExtendedLifetime(scratch) {} }
        let preferences = Preferences(defaults), engine = RequestEngine(), login = OpenAtLogin(Item(), stays: isOn)
        if !isOn { (preferences.pluginsOff, preferences.answers) = (["agents", "code"], false) }
        login.turn(on: isOn)
        let clients = KnownClients(defaults)
        if isOn {
            clients.set(.signed(team: "T", identifier: "org.farm", name: "Print Farm"), isAllowed: true)
            clients.set(try #require(.named("my-script")), isAllowed: false)
        }
        let plugins = Plugins(.all(engine: engine, isAnsweringOff: false, preferences, clients, nil, RunningSessions()), preferences)
        let answering = Answering(preferences, gate: engine.gate, hasFailed: false), running = RunningSessions()
        let connections = [AgentConnection(id: "claude", words: .claude, store: LinkStore(Logins(isLinked: isOn))), AgentConnection(id: "codex", words: .codex, store: LinkStore(Logins(isLinked: isOn, names: [nil], isOutdated: isOn)))]
        for connection in connections { await connection.store.look() }
        #expect(Set(ConnectedLogin.all(of: connections).map(\.id)).count == 3) // else two rows are drawn as one
        let updates = isOn ? UpdateStore(Updates()) : nil // a build of one's own has none
        updates?.start()
        let settings = SettingsWindow([
            .general(login, preferences, updates, hasNotch: { isOn }, version: "0.1.0"), .plugins(plugins), .sessions(preferences, answering, connections, running, TabAccess([])) { plugins.isOn("agents") },
            .programs(clients) { isOn },
        ], onLook: {}, leave: {})
        settings.prepare()
        let window = try #require(settings.window), view = try #require(window.contentView?.superview)
        (window.contentViewController as? NSTabViewController)?.selectedTabViewItemIndex = index
        try await Task.sleep(for: .milliseconds(400))
        #expect(window.title == ["General", "Plugins", "Sessions", "Programs"][index])
        #expect(window.contentLayoutRect.height > 80 && window.contentLayoutRect.height < 500, "\(window.contentLayoutRect.height)")
        try picture(of: view, "settings-\(window.title)-\(isOn)")
    }
}
