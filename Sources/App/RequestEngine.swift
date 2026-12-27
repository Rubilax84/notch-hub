import AppKit
import ClaudeAdapter
import Core
import Transport

/// The parts that answer requests, connected: socket, Claude's format, broker, and the signs that nobody is looking.
@MainActor
final class RequestEngine {
    let broker = RequestBroker()
    private var server: SocketServer?
    private var following: Task<Void, Never>?
    private var absences: [Task<Void, Never>] = []

    /// Only once there is a screen that shows the broker's cards: from then on requests come in and wait for it.
    /// Throws `SocketFolder.Failure.inUse` when another copy of the app is running.
    func start(in folder: SocketFolder = .standard) throws {
        let server = try SocketServer(in: folder)
        self.server = server
        following = Task { [broker] in await broker.follow(ClaudeRequestSource(connections: server.events)) }
        let workspace = NSWorkspace.shared.notificationCenter
        absences = [
            letGo(at: NSWorkspace.willSleepNotification, from: workspace),
            letGo(at: NSWorkspace.sessionDidResignActiveNotification, from: workspace),
            // Not in the public documentation; without it the deadline still ends the cards.
            letGo(at: Notification.Name("com.apple.screenIsLocked"), from: DistributedNotificationCenter.default()),
        ]
    }

    func stop() {
        absences.forEach { $0.cancel() }
        server?.stop()
    }

    /// The same sessions, with the broker looking on.
    func watching(_ source: some SessionSource) -> some SessionSource {
        ObservedSessionSource(source) { [broker] in await broker.update($0) }
    }

    private func letGo(at name: Notification.Name, from center: NotificationCenter) -> Task<Void, Never> {
        Task { [broker] in
            for await _ in center.notifications(named: name).map({ _ in () }) { await broker.releaseAll() }
        }
    }
}
