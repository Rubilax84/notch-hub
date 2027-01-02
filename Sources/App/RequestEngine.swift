import AppKit
import ClaudeAdapter
import CodexAdapter
import Core
import HookRequests
import Transport

/// The parts that answer requests, connected: socket, the agents' formats, broker, and the signs that nobody is looking.
@MainActor
final class RequestEngine {
    let broker: RequestBroker
    let gate: AnsweringGate
    /// Turns that were stopped or broken off, here or on a server, as hooks and the files of sessions tell of them. They come through whether or not requests are answered here.
    let stops = TurnStops()
    /// What sessions of the Claude app have asked at the end of a turn. Only shown.
    let questions = TurnQuestions()
    /// How sessions of Claude work, here and on servers, for the card of a plan.
    let modes = ClaudeModes()
    /// What sessions of Codex wait for, here and on servers, for the list.
    let asks = CodexAsks()
    private var server: SocketServer?
    private var following: Task<Void, Never>?
    private var absences: [Task<Void, Never>] = []

    init() {
        let broker = RequestBroker(isAccepting: false)
        self.broker = broker
        gate = AnsweringGate { await broker.setAccepting($0) }
    }

    /// From here on requests come in. They wait for an answer while the gate is open, and go straight back while it is not.
    /// Throws `SocketFolder.Failure.inUse` when another copy of the app is running.
    func start(in folder: SocketFolder = .standard) throws {
        let server = try SocketServer(in: folder)
        self.server = server
        following = Task { [broker, stops, questions, modes, asks] in
            let requests = HookRequestSource(connections: server.events, dialects: [ClaudeDialect(modes: modes), CodexDialect(reviewsItself: TurnReviewer.isCodex)]) { message in
                guard let notice = ClaudeNotice(message) else { return }
                NextStep(claude: notice).map(questions.tell)
                ModeSeen(claude: notice).map(modes.tell)
                TurnStop(claude: notice).map(stops.tell)
            }
            await broker.follow(ObservedRequestSource(requests) { asks.hear($0) })
        }
        let workspace = NSWorkspace.shared.notificationCenter
        absences = [
            tell(.awake, false, at: NSWorkspace.willSleepNotification, from: workspace),
            tell(.awake, true, at: NSWorkspace.didWakeNotification, from: workspace),
            tell(.present, false, at: NSWorkspace.sessionDidResignActiveNotification, from: workspace),
            tell(.present, true, at: NSWorkspace.sessionDidBecomeActiveNotification, from: workspace),
            // Not in the public documentation; without it the deadline still ends the cards. It lets go once and does not shut the gate:
            // an unlocking that is never told would keep it shut for good.
            letGo(at: Notification.Name("com.apple.screenIsLocked"), from: DistributedNotificationCenter.default()),
        ]
    }

    func stop() {
        absences.forEach { $0.cancel() }
        server?.stop()
    }

    /// The same sessions, with the broker looking on. It hears of the end of a turn at once, and the list a moment later, when `stops` has told how it ended.
    func watching(_ source: some SessionSource) -> some SessionSource {
        SettledEnds(ObservedSessionSource(source) { [broker] in await broker.update($0, of: $1) })
    }

    private func tell(_ need: AnsweringGate.Need, _ isMet: Bool, at name: Notification.Name, from center: NotificationCenter) -> Task<Void, Never> {
        Task { [gate] in
            for await _ in center.notifications(named: name).map({ _ in () }) { gate.set(need, isMet) }
        }
    }

    private func letGo(at name: Notification.Name, from center: NotificationCenter) -> Task<Void, Never> {
        Task { [broker] in
            for await _ in center.notifications(named: name).map({ _ in () }) { await broker.releaseAll() }
        }
    }
}
