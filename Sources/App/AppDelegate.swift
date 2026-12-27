import AgentsFeature
import AppKit
import ClaudeAdapter
import NotchShell

/// Creates the parts and connects them.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var shell: NotchShell<SessionListView>?
    private var following: Task<Void, Never>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let store = AgentsStore { [weak self] in self?.shell?.show($0) }
        let activator = OwningAppActivator()
        let shell = NotchShell(title: "Sessions", signal: store.signal, onClose: { store.markSeen() }) { dismiss in
            SessionListView(store: store) { session in
                if activator.open(session) { dismiss() } else { NSSound.beep() }
            }
        }
        self.shell = shell
        shell.start()

        let folders = ClaudeConfigFolders.find(in: FileManager.default.homeDirectoryForCurrentUser)
        following = Task { await store.follow(ClaudeSessionSource(configFolders: folders)) }
    }
}
