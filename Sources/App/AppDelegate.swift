import AppKit
import HubKit
import LoadFeature
import MacLoad
import NotchShell
import SettingsWindow
import Transport

/// Creates the parts and connects them.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let socketFolder: SocketFolder
    private let quit: () -> Void
    private let engine = RequestEngine()
    private var hub: ModuleHub?
    private var settings: SettingsWindow?

    init(socketFolder: SocketFolder = .standard, quit: @escaping () -> Void = { NSApplication.shared.terminate(nil) }) {
        self.socketFolder = socketFolder
        self.quit = quit
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Before anything is on the screen, so that a copy that is not needed leaves unseen.
        let start = AnsweringStart { try engine.start(in: socketFolder) }
        if start == .notNeeded { return quit() }

        // The order here is the order in the open hub. A new module is one more line.
        let hub = ModuleHub([
            .claude(answeredBy: engine, isAnsweringOff: start == .off),
            .load(from: MacLoadSource(), uses: MacUseSource(), strains: MacStrainSource()),
            .limits(),
            .code(),
        ])
        let login = OpenAtLogin()
        let settings = SettingsWindow([.general(login)]) { login.refresh() }
        NSApplication.shared.mainMenu = MainMenu.make { settings.show() }
        let shell = NotchShell(signal: hub.signal, commands: [MenuCommand("Settings…") { settings.show() }], onClose: { hub.seen() }) { page, dismiss in
            HubView(hub: hub, page: page, dismiss: dismiss)
        }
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
