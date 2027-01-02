import Core
import Foundation
import HookRequests
import RemoteHosts
import Synchronization
import SystemWatch

/// Codex's sessions on another computer, over all the connections to it.
public struct RemoteCodexSessions: SessionSource {
    private let relay: RelayedSessionSource
    private let asks: CodexAsks
    private let stopped: @Sendable (TurnStop) -> Void

    /// `stopped` hears of each turn that ends there by an error. An earlier helper does not tell of them.
    public init(of source: AgentSource, asks: CodexAsks = CodexAsks(), stopped: @escaping @Sendable (TurnStop) -> Void = { _ in }) {
        (relay, self.asks, self.stopped) = (RelayedSessionSource(source), asks, stopped)
    }

    public var source: AgentSource { relay.source }
    /// For one reader.
    public func reports() -> AsyncStream<SourceReport> { relay.reports() }

    /// Runs for as long as one connection brings lists.
    public func follow(_ lists: AsyncStream<HeldSessionList>) async {
        var reader = RemoteRolloutReader(source: source, asks: asks, stopped: stopped)
        await relay.follow(lists.again(at: asks.news())) { reader.news($0) }
    }
}

/// Reads one list after the other by the rules for the rollouts on this Mac. The server is not trusted: what is beyond reason is not read.
struct RemoteRolloutReader {
    private struct Known {
        let since: Date
        let lag: Double
    }

    /// The helper tells when a command began by the second in which that computer was started.
    private static let coarseness = 1.0

    let source: AgentSource
    let asks: CodexAsks
    /// By the id of the session.
    private var last: [String: Known] = [:]
    /// The smallest lag so far. Each has the way of its message in it, and this one the shortest.
    private var leastLag = Double.infinity
    private var told: SourceReport?
    private var ends: EndsBetweenLists

    init(source: AgentSource, asks: CodexAsks = CodexAsks(), stopped: @escaping (TurnStop) -> Void = { _ in }) {
        (self.source, self.asks) = (source, asks)
        ends = EndsBetweenLists(stopped: stopped)
    }

    /// `nil` where all is as it was told last: a list comes with each command, and mostly nothing of that is shown.
    mutating func news(_ list: HeldSessionList) -> SourceReport? {
        let report = read(list)
        defer { told = report }
        return report == told ? nil : report
    }

    mutating func read(_ list: HeldSessionList) -> SourceReport {
        leastLag = min(leastLag, list.lag)
        let holders = Dictionary(list.processes.map { ($0.id, RunningProgram($0)) }) { first, _ in first }
        var known: [String: Known] = [:], changes: [String: LastChange] = [:]
        let rollouts = list.sessions.compactMap { session -> HeldRollout? in
            guard let holder = holders[session.holder] else { return nil }
            guard let fields = Fields(session.contents) else {
                return HeldRollout(holder: holder, head: nil, title: "", isJustBegun: false, isWorking: false, since: .distantPast)
            }
            let since = fields.changedAt
            // No two messages take the same time. What has not changed there does not change here either.
            let lag = last[fields.id].flatMap { $0.since == since ? $0.lag : nil } ?? list.lag
            // One session may be in two files: the later one tells how it is, as in `HeldRollouts`.
            if known[fields.id].map({ $0.since < since }) ?? true {
                known[fields.id] = Known(since: since, lag: lag)
                changes[fields.id] = LastChange(at: since, stopped: fields.stopped)
            }
            return HeldRollout(
                holder: holder, head: Rollout.Head(id: fields.id, folder: fields.cwd, source: fields.source),
                title: (fields.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines), isJustBegun: false, isWorking: session.isWorking, since: since,
                waitsSince: waitsSince(fields, lag: list.lag), lag: lag
            )
        }
        last = known
        let report = HeldRollouts(source: source, terminals: holders.values.filter(\.hasTerminal)).report(of: rollouts)
        ends.follow(report.sessions, changes, made: list.made)
        return report
    }

    /// By the clock of this Mac. A list with a greater lag than another was long on its way, and may have an older sign than it seems, or the clock
    /// there was set back, and the sign is as new as it seems: nobody can tell.
    private func waitsSince(_ fields: Fields, lag: Double) -> Date? {
        let signs = [fields.changedAt, RolloutTurns.time(fields.result), fields.commandBegan.map { $0 + Self.coarseness }]
        func here(_ lag: Double) -> [Date?] { signs.map { $0.map { $0 + lag } } }
        return asks.waiting(SessionID(source: source, value: fields.id), signs: here(leastLag), doubtful: here(lag), seesAnswers: fields.command != nil)
    }
}

/// When a session there began or ended its last turn, by the clock there, and why that was stopped, if it was.
private struct LastChange {
    let at: Date
    let stopped: StopCause?
}

/// Finds the turns that have ended between two lists of a connection, and tells of those that an error has ended. The helper looks every 2 s, and a turn
/// may begin and end in between: so what counts is when it has ended, not whether it was seen at work. What was so in the first list is from before.
private struct EndsBetweenLists {
    private var changes: [String: LastChange] = [:]
    private var made: Date?
    private let stopped: (TurnStop) -> Void

    init(stopped: @escaping (TurnStop) -> Void) { self.stopped = stopped }

    /// `made` is when the list was made that these are from, by the clock there.
    mutating func follow(_ sessions: [Session], _ changes: [String: LastChange], made: Date) {
        defer { (self.changes, self.made) = (changes, made) }
        guard let before = self.made else { return }
        for session in sessions where session.activity == .idle {
            guard let last = changes[session.id.value], let cause = last.stopped, last.at > self.changes[session.id.value]?.at ?? before else { continue }
            stopped(TurnStop(session: session.id, moment: session.since, cause: cause))
        }
    }
}

/// What the helper has picked out of a rollout (`helper/src/codex.rs`), each as it was written there.
private struct Fields: Decodable {
    /// A path has no more room than this on Linux, nor on a Mac, and no name or id is as long.
    private static let longest = 4096

    let id: String
    let cwd: String
    let source: String?
    let since: String?
    let title: String?
    /// When something that was to be done was last over, or refused.
    let result: String?
    /// When the latest command of its process began that still runs, in milliseconds since 1970, and 0 for none. `nil` from a helper that does not look.
    let command: UInt64?
    /// Why an error has ended the last turn, by our own name for it. `nil` also from a helper that does not tell.
    let stopped: StopCause?

    init?(_ contents: Data) {
        guard JSONValue.isShallow(contents), let fields = try? JSONDecoder().decode(Self.self, from: contents),
              [fields.id, fields.cwd, fields.title ?? ""].allSatisfy({ $0.utf8.count <= Self.longest })
        else { return nil }
        self = fields
    }

    var changedAt: Date { RolloutTurns.time(since) ?? .distantPast }
    var commandBegan: Date? { command.flatMap { $0 == 0 ? nil : Date(told: Double($0) / 1000) } }
}

extension AsyncStream where Element: Sendable {
    /// Gives the last one once more each time something else has changed that it is read by. It ends with the elements. Each is the whole, so whoever
    /// comes late gets the latest alone.
    func again(at changes: AsyncStream<Void>) -> AsyncStream {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let last = Mutex<Element?>(nil)
            let listening = Task { for await _ in changes { last.withLock { $0.map { _ = continuation.yield($0) } } } }
            let passing = Task {
                for await element in self {
                    last.withLock {
                        $0 = element
                        continuation.yield(element)
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                listening.cancel()
                passing.cancel()
            }
        }
    }
}

private extension RunningProgram {
    /// Without its start nobody can say that a turn is from before it.
    init(_ process: RemoteProcess) {
        self.init(id: process.id, hasTerminal: process.hasTerminal, isOnItsOwn: process.isOnItsOwn, started: process.started ?? .distantPast)
    }
}
