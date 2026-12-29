import Observation
import RemoteHosts

/// Keeps up a connection to each server that is wanted, and tells how it stands with it.
@MainActor @Observable
final class ServerConnections {
    /// Keeps one up until it is cancelled or trying again is of no use, and tells each change.
    typealias Connect = @MainActor (RemoteHost, _ tell: @escaping @Sendable (RemoteState) -> Void) async -> Void

    private struct Line {
        /// `nil` when it is to end.
        var attempt: Int?
        let task: Task<Void, Never>
    }

    private(set) var states: [RemoteHost: RemoteState] = [:]
    /// Counts how often the user has asked for a server anew.
    private var attempts: [RemoteHost: Int] = [:]

    /// After `takenOver`, which is not tried again by itself: two hubs would take it from each other for ever.
    func retry(_ host: RemoteHost) { attempts[host, default: 0] += 1 }

    /// Runs until it is cancelled, and returns when all have ended.
    func follow(_ wanted: @escaping @MainActor () -> Set<RemoteHost>, _ connect: @escaping Connect) async {
        var lines: [RemoteHost: Line] = [:]
        for await wanted in Observations({ [attempts = { self.attempts }] in Dictionary(uniqueKeysWithValues: wanted().map { ($0, attempts()[$0, default: 0]) }) }) {
            for (host, line) in lines where line.attempt != wanted[host] {
                line.task.cancel()
                lines[host]?.attempt = nil
            }
            for (host, attempt) in wanted where lines[host]?.attempt == nil {
                let earlier = lines[host]?.task
                lines[host] = Line(attempt: attempt, task: Task {
                    await earlier?.value // two of one server would take it from each other
                    if !Task.isCancelled { await keepUp(host, connect) }
                })
            }
        }
        lines.values.forEach { $0.task.cancel() }
        for line in lines.values { await line.task.value }
    }

    private func keepUp(_ host: RemoteHost, _ connect: Connect) async {
        let (told, tell) = AsyncStream.makeStream(of: RemoteState.self)
        let listening = Task { for await state in told { states[host] = state } }
        await connect(host) { tell.yield($0) }
        tell.finish()
        await listening.value
        if Task.isCancelled { states[host] = nil }
    }
}
