import CodeHosts
import Foundation

/// Asks each login when its time has come, and one round at a time. What is told goes on to whoever has it follow.
@MainActor
final class CodeAsker {
    private let findHosts: @Sendable () -> [any CodeHost]
    private let news: any CodeNews
    private let now: () -> Date
    private let wait: @Sendable (TimeInterval) async throws -> Void
    private var pace = CodePace()
    private var isHeld = false
    /// How many views show it, one on each display that is open.
    private var watchers = 0
    /// The hub was opened, and nobody was asked since.
    private var isOpened = false
    private var steps: AsyncStream<Void>.Continuation?
    /// The one wait until somebody is to be asked again.
    private var alarm: Task<Void, Never>?

    init(
        hosts: @escaping @Sendable () -> [any CodeHost], news: any CodeNews, now: @escaping () -> Date,
        wait: @escaping @Sendable (TimeInterval) async throws -> Void
    ) {
        findHosts = hosts
        self.news = news
        self.now = now
        self.wait = wait
    }

    /// Somebody looks, until this is cancelled.
    func watch() async {
        watchers += 1
        steps?.yield()
        for await _ in AsyncStream(Never.self, { _ in }) {} // never says anything, and ends when it is cancelled
        watchers -= 1
        steps?.yield()
    }

    /// The hub was opened. For this once it is as if somebody looked: with nothing to show there is nothing to look at.
    func opened() {
        isOpened = true
        steps?.yield()
    }

    /// Works until it is cancelled; an asking under way ends with it, and its programs too.
    ///
    /// `hear` is given each answer as it comes, and tells whether the user waits for a build there. `meet` is told after each round who is there.
    func follow(hear: (CodeAnswer, CodeLogin) -> Bool, meet: ([CodeLogin]) -> Void) async {
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        steps = continuation
        pace = CodePace() // what was broken off does not count as asked
        isHeld = false
        let listening = Task { for await signal in news.signals() { heed(signal) } }
        continuation.yield()
        for await _ in stream { await step(hear: hear, meet: meet) }
        listening.cancel()
        alarm?.cancel()
    }

    private func heed(_ signal: CodeSignal) {
        isHeld = signal == .hold
        if signal == .askNow { pace.want() }
        steps?.yield()
    }

    /// Asks those whose time has come, all side by side, and sets the alarm for the next.
    private func step(hear: (CodeAnswer, CodeLogin) -> Bool, meet: ([CodeLogin]) -> Void) async {
        alarm?.cancel()
        defer { isOpened = false }
        guard !isHeld else { return }
        let hosts = await Self.look(findHosts)
        let isWatched = watchers > 0 || isOpened
        let due = hosts.filter { pace.due($0.login, isWatched: isWatched, at: now()) <= now() }
        due.forEach { pace.begin($0.login, at: now()) }
        await withTaskGroup(of: (CodeLogin, CodeAnswer).self) { group in
            for host in due { group.addTask { (host.login, await host.look()) } }
            for await (login, answer) in group where !Task.isCancelled {
                pace.hear(answer, from: login, isRunning: hear(answer, login), at: now())
            }
        }
        meet(hosts.map(\.login))
        setAlarm(for: hosts.map(\.login))
    }

    private func setAlarm(for logins: [CodeLogin]) {
        let now = now()
        let next = logins.map { pace.due($0, isWatched: watchers > 0, at: now) }.min() ?? now + CodePace.absent
        alarm = Task { [wait, steps] in
            if (try? await wait(max(next.timeIntervalSince(now), 0))) != nil { steps?.yield() }
        }
    }

    /// Off the main thread, for it reads folders.
    @concurrent nonisolated private static func look(_ find: @escaping @Sendable () -> [any CodeHost]) async -> [any CodeHost] { find() }
}
