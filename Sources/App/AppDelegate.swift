import AppKit
import HubKit
import LoadFeature
import MacLoad
import NotchShell
import Transport

/// Creates the parts and connects them.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let socketFolder: SocketFolder
    private let quit: () -> Void
    private let engine = RequestEngine()
    private var hub: ModuleHub?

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
        let shell = NotchShell(signal: hub.signal, switches: [OpenAtLogin()], onClose: { hub.seen() }) { page, dismiss in
            HubView(hub: hub, page: page, dismiss: dismiss)
        }
        shell.start()
        hub.start { shell.show($0) }
        self.hub = hub
    }

    func applicationWillTerminate(_ notification: Notification) { engine.stop() }
}
