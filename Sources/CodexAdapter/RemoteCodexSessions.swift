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

    public init(of source: AgentSource, asks: CodexAsks = CodexAsks()) { (relay, self.asks) = (RelayedSessionSource(source), asks) }

    public var source: AgentSource { relay.source }
    /// For one reader.
    public func reports() -> AsyncStream<SourceReport> { relay.reports() }

    /// Runs for as long as one connection brings lists.
    public func follow(_ lists: AsyncStream<HeldSessionList>) async {
        var reader = RemoteRolloutReader(source: source, asks: asks)
        await relay.follow(lists.again(at: asks.news())) { reader.read($0) }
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

    init(source: AgentSource, asks: CodexAsks = CodexAsks()) { (self.source, self.asks) = (source, asks) }

    mutating func read(_ list: HeldSessionList) -> SourceReport {
        let holders = Dictionary(list.processes.map { ($0.id, RunningProgram($0)) }) { first, _ in first }
        var known: [String: Known] = [:]
        let rollouts = list.sessions.compactMap { session -> HeldRollout? in
            guard let holder = holders[session.holder] else { return nil }
            guard let fields = Fields(session.contents) else {
                return HeldRollout(holder: holder, head: nil, title: "", isJustBegun: false, isWorking: false, since: .distantPast)
            }
            let since = fields.changedAt
            // No two messages take the same time. What has not changed there does not change here either.
            let lag = last[fields.id].flatMap { $0.since == since ? $0.lag : nil } ?? list.lag
            known[fields.id] = Known(since: since, lag: lag)
            return HeldRollout(
                holder: holder, head: Rollout.Head(id: fields.id, folder: fields.cwd, source: fields.source),
                title: (fields.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines), isJustBegun: false, isWorking: session.isWorking, since: since,
                waitsSince: waitsSince(fields, lag: list.lag), lag: lag
            )
        }
        last = known
        return HeldRollouts(source: source, terminals: holders.values.filter(\.hasTerminal)).report(of: rollouts)
    }

    /// By the clock of this Mac.
    private func waitsSince(_ fields: Fields, lag: Double) -> Date? {
        let signs = [fields.changedAt, Rollout.time(fields.result), fields.commandBegan.map { $0 + Self.coarseness }].map { $0.map { $0 + lag } }
        return asks.waiting(SessionID(source: source, value: fields.id), signs: signs, seesAnswers: fields.command != nil)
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

    init?(_ contents: Data) {
        guard JSONValue.isShallow(contents), let fields = try? JSONDecoder().decode(Self.self, from: contents),
              [fields.id, fields.cwd, fields.title ?? ""].allSatisfy({ $0.utf8.count <= Self.longest })
        else { return nil }
        self = fields
    }

    var changedAt: Date { Rollout.time(since) ?? .distantPast }
    var commandBegan: Date? { command.flatMap { $0 == 0 ? nil : Date(told: Double($0) / 1000) } }
}

private extension AsyncStream where Element: Sendable {
    /// Gives the last one once more each time something else has changed that it is read by. It ends with the elements.
    func again(at changes: AsyncStream<Void>) -> AsyncStream {
        AsyncStream { continuation in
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
