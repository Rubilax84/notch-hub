import Foundation
import Synchronization

/// How it stands with a server.
public enum RemoteState: Equatable, Sendable {
    case off, connecting, connected
    /// Connected, to a helper that an earlier hub has put there. All works as it did with that one.
    case outdated
    /// It is tried again and again meanwhile.
    case unreachable(Obstacle?)
    /// The helper is not there, or it is one of another version.
    case needsSettingUp
    /// Another hub has connected to it: the requests go there.
    case takenOver

    /// Somebody has let us in there.
    public var wasReached: Bool {
        switch self {
        case .connected, .outdated, .needsSettingUp, .takenOver: true
        case .unreachable(let obstacle): obstacle == .noPlace
        case .off, .connecting: false
        }
    }
}

/// Keeps up the connection to one server for as long as it runs.
public struct RemoteServer: Sendable {
    /// Signing in may take a touch or a code in some other window.
    static let patience = Duration.seconds(60)
    /// What the helper ends with when it is of another version, and a shell when it cannot start it or does not find it.
    private static let setUpCodes: Set<Int32> = [3, 126, 127]

    /// What the helper ends with when it cannot use its folder.
    private static let noPlaceCode: Int32 = 4

    private enum Attempt { case lost(lasted: Duration), unreached(Obstacle?), final(RemoteState) }

    private let host: RemoteHost
    private let lines: any RemoteLines
    private let clock: LinkClock
    private let nudge: Nudge
    private let tell: @Sendable (RemoteState) -> Void

    /// `tell` is called with each state, one after the other. After a `nudge` it does not wait as long as it would for the next try.
    public init<C: Clock>(
        _ host: RemoteHost, over lines: any RemoteLines, clock: C = ContinuousClock(), nudge: Nudge = Nudge(), tell: @escaping @Sendable (RemoteState) -> Void
    ) where C.Instant == ContinuousClock.Instant {
        self.host = host
        self.lines = lines
        self.clock = LinkClock(clock)
        self.nudge = nudge
        self.tell = tell
    }

    /// Runs until it is cancelled, which is how it is turned off, or until trying again would be of no use.
    /// `serve` is given each connection and is cancelled at the end of it.
    public func run(_ serve: @escaping @Sendable (RemoteLink) async -> Void) async {
        var reconnection = Reconnection()
        while !Task.isCancelled {
            tell(.connecting)
            let nudges = nudge.count
            let attempt = await attempt(serve), obstacle: Obstacle?, lasted: Duration?
            if Task.isCancelled { break }
            switch attempt {
            case .final(let state): return tell(state)
            case .lost(let duration): (obstacle, lasted) = (nil, duration)
            case .unreached(let reason): (obstacle, lasted) = (reason, nil)
            }
            tell(.unreachable(obstacle))
            if await pause(reconnection.pause(after: lasted), unlessAfter: nudges) { reconnection.beginAnew() }
        }
        tell(.off)
    }

    /// `true` when it was cut short: there were more nudges than when the last try began.
    private func pause(_ time: Duration, unlessAfter nudges: Int) async -> Bool {
        let start = clock.now()
        try? await clock.sleep(start.advanced(by: Reconnection.shortest))
        guard time > Reconnection.shortest else { return nudge.count > nudges }
        return await withTaskGroup(of: Void.self) { [clock, nudge] group in
            group.addTask { try? await clock.sleep(start.advanced(by: time)) }
            group.addTask { await nudge.comes(after: nudges) }
            await group.next()
            group.cancelAll()
            return nudge.count > nudges
        }
    }

    private func attempt(_ serve: @escaping @Sendable (RemoteLink) async -> Void) async -> Attempt {
        guard let line = lines.open(to: host) else { return .unreached(nil) }
        return await withTaskCancellationHandler {
            var frames = FrameReader(line, clock: clock)
            let isLate = Atomic(false)
            let late = clock.after(Self.patience) {
                isLate.store(true, ordering: .relaxed)
                line.giveUp()
            }
            let helper = await frames.findHelper(), hello = helper == nil ? nil : await frames.next()
            late.cancel()
            guard let helper, let link = RemoteLink(line, hello: hello, clock: clock) else {
                line.end()
                return switch await line.ending() {
                case .ended(Self.noPlaceCode): .unreached(.noPlace)
                case .ended(let code) where Self.setUpCodes.contains(code): .final(.needsSettingUp)
                case .ended: .unreached(nil)
                case .unreached(let obstacle): .unreached(obstacle ?? (isLate.load(ordering: .relaxed) ? .noAnswer : nil))
                }
            }
            let start = clock.now()
            tell(helper < HelperStart.newest ? .outdated : .connected)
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
