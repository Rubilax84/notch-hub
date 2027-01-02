import AppKit
import HubKit
import NotchShell
import Observation
import SettingsWindow
import SparkleUpdates
import Transport
import UpdateFeature

/// Creates the parts and connects them.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let socketFolder: SocketFolder
    private let openOther: () async -> Void
    private let quit: () -> Void
    private let preferences: Preferences
    private let engine = RequestEngine()
    private var servers: Servers?
    private var hub: ModuleHub?
    private var settings: SettingsWindow?
    private var voice: VoiceDesk?
    private var phone: PhoneDesk?
    private var choosing: Task<Void, Never>?

    init(
        socketFolder: SocketFolder = .standard, preferences: Preferences = Preferences(), openOther: @escaping () async -> Void = OtherCopy.open,
        quit: @escaping () -> Void = { NSApplication.shared.terminate(nil) }
    ) {
        self.socketFolder = socketFolder
        self.preferences = preferences
        self.openOther = openOther
        self.quit = quit
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let first = FirstStart(preferences, socketFolder)
        // Before anything is on the screen, so that a copy that is not needed leaves unseen. Whoever has opened it sees that one is there.
        let start = AnsweringStart { try engine.start(in: socketFolder) }
        if start == .notNeeded {
            Task { [openOther, quit] in
                await openOther()
                quit()
            }
            return
        }

        let voice = VoiceDesk(preferences.voice), phone = PhoneDesk(preferences.phone), clients = KnownClients(), servers = Servers(preferences), running = RunningSessions()
        let plugins = Plugins(.all(engine: engine, isAnsweringOff: start == .off, preferences, clients, servers, running, tellsOfCode: { phone?.tellsOfCode ?? false }), preferences)
        let connections = AgentConnection.all(), offers = connections.map { $0.offer(plugins, preferences) }
        let updates = SparkleUpdater().map { UpdateStore($0) }, always = (updates.map { [.update($0)] } ?? []) + offers
        let hub = ModuleHub(always + plugins.modules)
        plugins.onChange = { hub.set(always + $0) }

        let settings = SettingsWindow.hub(plugins, preferences, clients, connections, Answering(preferences, gate: engine.gate, hasFailed: start == .off), updates, servers, running, voice, phone)
        NSApplication.shared.mainMenu = MainMenu.make(update: updates.map { updates in { updates.check() } }) { settings.show() }
        let shell = NotchShell(
            signal: hub.signal, commands: [.showClosed(of: hub)] + (voice?.commands ?? []) + [MenuCommand("Settings…") { settings.show() }], novelty: preferences.novelty,
            onRoom: { [engine] in engine.gate.set(.shown, $0) }, onOpen: { hub.opened() }, onClose: { hub.seen() }, onWords: { hub.followNote($0, in: $1) }
        ) { page, dismiss in
            HubView(hub: hub, page: page, dismiss: dismiss)
        }
        (shell.capsule, shell.lightsUp) = (preferences.capsule, preferences.lightsUp) // before the first signal, which would show a capsule and light up
        choosing = Task { [preferences] in
            for await chosen in Observations({ (capsule: preferences.capsule, lightsUp: preferences.lightsUp) }) { (shell.capsule, shell.lightsUp) = chosen }
        }
        shell.start()
        voice?.start(shell) // before the first signal: what the last run has told is known to the shell
        phone?.start(shell) // so that it hears of all that is new
        hub.start { shell.show($0) }
        updates?.start()
        self.servers = servers
        self.voice = voice
        self.phone = phone
        self.hub = hub
        self.settings = settings
        if first.isNow { settings.show() }
    }

    /// The app was opened again, as from Finder. With no notch and no capsule on the screen there is no other way in.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        settings?.show()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        engine.stop()
        servers?.end()
    }
}
