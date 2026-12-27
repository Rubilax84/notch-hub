import AgentsFeature
import AppKit
import ClaudeAdapter
import Core
import NotchShell
import SwiftUI
import Transport

/// Creates the parts and connects them.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let socketFolder: SocketFolder
    private let quit: () -> Void
    private let engine = RequestEngine()
    private var show: () -> Void = {}
    private var following: [Task<Void, Never>] = []

    init(socketFolder: SocketFolder = .standard, quit: @escaping () -> Void = { NSApplication.shared.terminate(nil) }) {
        self.socketFolder = socketFolder
        self.quit = quit
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Before anything is on the screen, so that a copy that is not needed leaves unseen.
        let start = AnsweringStart { try engine.start(in: socketFolder) }
        if start == .notNeeded { return quit() }

        let sessions = AgentsStore { [weak self] in self?.show() }
        let requests = RequestStore(broker: engine.broker) { [weak self] in self?.show() }
        let signal = { HubSignal(sessions: sessions, requests: requests) }
        let opener = SessionOpener()
        let shell = NotchShell(title: "Sessions", signal: signal(), onClose: { sessions.markSeen() }) { page, dismiss in
            let open = { (session: Session) in
                let isOpen = opener.open(session)
                if isOpen { dismiss() } else { NSSound.beep() }
                return isOpen
            }
            switch page {
            case .overview: SessionListView(store: sessions, isAnsweringOff: start == .off) { _ = open($0) }
            case .attention: RequestCardView(store: requests, sessions: sessions, open: open)
            }
        }
        show = { shell.show(signal()) }
        shell.start()

        let source = engine.watching(ClaudeSessionSource())
        following = [Task { await sessions.follow(source) }, Task { await requests.follow() }]
    }

    func applicationWillTerminate(_ notification: Notification) { engine.stop() }
}
