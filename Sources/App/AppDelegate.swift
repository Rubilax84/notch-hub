import AgentsFeature
import AppKit
import ClaudeAdapter
import NotchShell

/// Creates the parts and connects them.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var shell: NotchShell<SessionListView>?
    private var following: Task<Void, Never>?
    /// Not started yet: nothing shows its cards. The feature that does calls `start()` and uses `broker`.
    private let requests = RequestEngine()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let store = AgentsStore { [weak self] in self?.shell?.show($0) }
        let opener = SessionOpener()
        let shell = NotchShell(title: "Sessions", signal: store.signal, onClose: { store.markSeen() }) { dismiss in
            SessionListView(store: store) { session in
                if opener.open(session) { dismiss() } else { NSSound.beep() }
            }
        }
        self.shell = shell
        shell.start()

        let folders = ClaudeConfigFolders.find(in: FileManager.default.homeDirectoryForCurrentUser)
        let sessions = requests.watching(ClaudeSessionSource(configFolders: folders))
        following = Task { await store.follow(sessions) }
    }
}
