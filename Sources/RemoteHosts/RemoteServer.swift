import Foundation

/// How it stands with a server.
public enum RemoteState: Equatable, Sendable {
    case off, connecting, connected
    /// It is tried again and again meanwhile.
    case unreachable
    /// The helper is not there, or it is one of another version.
    case needsSettingUp
    /// Another hub has connected to it: the requests go there.
    case takenOver
}

/// Keeps up the connection to one server for as long as it runs.
public struct RemoteServer: Sendable {
    /// Signing in may take a touch or a code in some other window.
    static let patience = Duration.seconds(60)
    /// What the helper ends with when it is of another version, and a shell when it cannot start it or does not find it.
    private static let setUpCodes: Set<Int32> = [3, 126, 127]

    private enum Attempt { case lost(lasted: Duration?), final(RemoteState) }

    private let host: RemoteHost
    private let lines: any RemoteLines
    private let clock: LinkClock
    private let tell: @Sendable (RemoteState) -> Void

    /// `tell` is called with each state, one after the other.
    public init<C: Clock>(
        _ host: RemoteHost, over lines: any RemoteLines, clock: C = ContinuousClock(), tell: @escaping @Sendable (RemoteState) -> Void
    ) where C.Instant == ContinuousClock.Instant {
        self.host = host
        self.lines = lines
        self.clock = LinkClock(clock)
        self.tell = tell
    }

    /// Runs until it is cancelled, which is how it is turned off, or until trying again would be of no use.
    /// `serve` is given each connection and is cancelled at the end of it.
    public func run(_ serve: @escaping @Sendable (RemoteLink) async -> Void) async {
        var reconnection = Reconnection()
        while !Task.isCancelled {
            tell(.connecting)
            switch await attempt(serve) {
            case .final(let state) where !Task.isCancelled: return tell(state)
            case .lost(let lasted) where !Task.isCancelled:
                tell(.unreachable)
                try? await clock.sleep(clock.now().advanced(by: reconnection.pause(after: lasted)))
            case .final, .lost: break
            }
        }
        tell(.off)
    }

    private func attempt(_ serve: @escaping @Sendable (RemoteLink) async -> Void) async -> Attempt {
        guard let line = lines.open(to: host) else { return .lost(lasted: nil) }
        return await withTaskCancellationHandler {
            var frames = FrameReader(line, clock: clock)
            let late = clock.after(Self.patience) { line.end() }
            let hello = await frames.next()
            late.cancel()
            guard let link = RemoteLink(line, hello: hello, clock: clock) else {
                line.end()
                return if case .ended(let code) = await line.ending(), Self.setUpCodes.contains(code) { .final(.needsSettingUp) } else { .lost(lasted: nil) }
            }
            let start = clock.now()
            tell(.connected)
            let serving = Task { await serve(link) }
            let end = await link.run(frames)
            serving.cancel()
            await serving.value
            return end == .takenOver ? .final(.takenOver) : .lost(lasted: start.duration(to: clock.now()))
        } onCancel: {
            line.end()
        }
    }
}
