import Activities
import AgentLink
import AppKit
import LinkFeature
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
        func logins() async -> [AgentLogin] { names.map { AgentLogin(id: $0 ?? "usual", name: $0, isLinked: isLinked && $0 == nil) } }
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

    /// Pictures to look at, where asked for: `NOTCH_PICTURES=<folder>`.
    @Test(arguments: [0, 1, 2, 3], [true, false])
    func eachPaneFitsItsWindow(index: Int, isOn: Bool) async throws {
        let name = "NotchHubTests-" + UUID().uuidString, defaults = try #require(UserDefaults(suiteName: name))
        defer { UserDefaults.standard.removePersistentDomain(forName: name) }
        let preferences = Preferences(defaults), engine = RequestEngine(), login = OpenAtLogin(Item())
        if !isOn { (preferences.pluginsOff, preferences.answers) = (["agents", "code"], false) }
        login.turn(on: isOn)
        let clients = KnownClients(defaults)
        if isOn {
            clients.set(.signed(team: "T", identifier: "org.farm", name: "Print Farm"), isAllowed: true)
            clients.set(try #require(.named("my-script")), isAllowed: false)
        }
        let plugins = Plugins(.all(engine: engine, isAnsweringOff: false, preferences, clients), preferences)
        let answering = Answering(preferences, gate: engine.gate, hasFailed: false)
        let connections = [AgentConnection(id: "claude", words: .claude, store: LinkStore(Logins(isLinked: isOn))), AgentConnection(id: "codex", words: .codex, store: LinkStore(Logins(isLinked: isOn, names: [nil])))]
        for connection in connections { await connection.store.look() }
        #expect(Set(ConnectedLogin.all(of: connections).map(\.id)).count == 3) // else two rows are drawn as one
        let updates = isOn ? UpdateStore(Updates()) : nil // a build of one's own has none
        updates?.start()
        let settings = SettingsWindow([
            .general(login, preferences, updates, version: "0.1.0"), .plugins(plugins), .sessions(preferences, answering, connections) { plugins.isOn("agents") },
            .programs(clients) { isOn },
        ], onLook: {}, leave: {})
        settings.prepare()
        let window = try #require(settings.window), view = try #require(window.contentView?.superview)
        (window.contentViewController as? NSTabViewController)?.selectedTabViewItemIndex = index
        try await Task.sleep(for: .milliseconds(400))
        #expect(window.title == ["General", "Plugins", "Sessions", "Programs"][index])
        #expect(window.contentLayoutRect.height > 80 && window.contentLayoutRect.height < 500)
        guard let folder = ProcessInfo.processInfo.environment["NOTCH_PICTURES"] else { return }
        let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: picture)
        try picture.representation(using: .png, properties: [:])?.write(to: URL(filePath: folder).appending(path: "settings-\(window.title)-\(isOn).png"))
    }
}
