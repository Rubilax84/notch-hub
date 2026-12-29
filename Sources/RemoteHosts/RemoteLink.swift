import Foundation
import Transport

/// One connection to the helper on a server, from its first word to its end: requests with the way back to each, and the lists of sessions.
public final class RemoteLink: Sendable {
    enum End { case takenOver, over }

    /// The user's home folder there.
    public let home: URL
    /// For one reader. Each request that comes is closed at the latest with the link.
    public var requests: AsyncStream<ServerEvent> { open.events }
    /// For one reader, who gets the latest list. Each is the whole.
    public let sessions: AsyncStream<SessionList>
    private let tellSessions: AsyncStream<SessionList>.Continuation
    private let open: OpenRequests
    private let line: any RemoteLine
    private let clock: LinkClock

    /// `nil` when `hello` is not what a helper says first.
    init?(_ line: any RemoteLine, hello: RemoteFrame?, clock: LinkClock) {
        guard let hello, hello.kind == .hello, let home = String(data: hello.payload, encoding: .utf8), home.hasPrefix("/"), home.utf8.count <= Int(PATH_MAX)
        else { return nil }
        self.home = URL(filePath: home, directoryHint: .isDirectory)
        self.line = line
        self.clock = clock
        open = OpenRequests(line, clock: clock)
        (sessions, tellSessions) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
    }

    /// Passes on what comes until the line is over. `frames` begin after the hello. After it nobody can be answered.
    func run(_ frames: FrameReader) async -> End {
        let pulse = Pulse(line, clock: clock)
        let beating = Task { await pulse.beat() }
        var frames = frames, end = End.over
        while let frame = await frames.next() {
            pulse.heard()
            if frame.kind == .takenOver { end = .takenOver }
            guard take(frame) else { break }
        }
        beating.cancel()
        line.end()
        open.end()
        tellSessions.finish()
        return end
    }

    /// `false` for what ends the link: the helper has said that it ends, or something that no helper says.
    private func take(_ frame: RemoteFrame) -> Bool {
        switch frame.kind {
        case .request: return open.take(frame)
        case .left: open.left(frame.id)
        case .delivered: open.settle(frame.id, .complete)
        case .notOpen: open.settle(frame.id, .nothing)
        case .sessions:
            guard let list = SessionList(reading: frame.payload, at: clock.date()) else { return false }
            tellSessions.yield(list)
        case .alive: break
        case .takenOver, .hello, .answer, .letGo: return false
        }
        return true
    }
}
