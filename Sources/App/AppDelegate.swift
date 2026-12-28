import AppKit
import HubKit
import LinkFeature
import NotchShell
import Observation
import SettingsWindow
import Transport

/// Creates the parts and connects them.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let socketFolder: SocketFolder
    private let quit: () -> Void
    private let preferences: Preferences
    private let engine = RequestEngine()
    private var hub: ModuleHub?
    private var settings: SettingsWindow?
    private var choosing: Task<Void, Never>?

    init(socketFolder: SocketFolder = .standard, preferences: Preferences = Preferences(), quit: @escaping () -> Void = { NSApplication.shared.terminate(nil) }) {
        self.socketFolder = socketFolder
        self.preferences = preferences
        self.quit = quit
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Before anything is on the screen, so that a copy that is not needed leaves unseen.
        let start = AnsweringStart { try engine.start(in: socketFolder) }
        if start == .notNeeded { return quit() }

        let plugins = Plugins(.all(engine: engine, isAnsweringOff: start == .off, preferences), preferences)
        let claude = LinkStore.claude(), offer = HubModule.claudeOffer(claude, plugins, preferences)
        let hub = ModuleHub([offer] + plugins.modules)
        plugins.onChange = { hub.set([offer] + $0) }

        let settings = SettingsWindow.hub(plugins, preferences, claude, Answering(preferences, gate: engine.gate, hasFailed: start == .off))
        NSApplication.shared.mainMenu = MainMenu.make { settings.show() }
        let shell = NotchShell(
            signal: hub.signal, commands: [MenuCommand("Settings…") { settings.show() }],
            onRoom: { [engine] in engine.gate.set(.shown, $0) }, onClose: { hub.seen() }
        ) { page, dismiss in
            HubView(hub: hub, page: page, dismiss: dismiss)
        }
        choosing = Task { [preferences] in for await rule in Observations({ preferences.capsule }) { shell.capsule = rule } }
        shell.start()
        hub.start { shell.show($0) }
        self.hub = hub
        self.settings = settings
    }

    /// The app was opened again, as from Finder. With no notch and no capsule on the screen there is no other way in.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        settings?.show()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) { engine.stop() }
}
