import Synchronization

/// Signs of life over one line, both ways: gives them, and ends the line when none has come for too long.
final class Pulse: Sendable {
    static let pause = Duration.seconds(5)
    static let silence = Duration.seconds(20)

    private let line: any RemoteLine
    private let clock: LinkClock
    private let heardAt: Mutex<ContinuousClock.Instant>

    init(_ line: any RemoteLine, clock: LinkClock) {
        self.line = line
        self.clock = clock
        heardAt = Mutex(clock.now())
    }

    /// Whatever comes from the helper is a sign, also a part of something long on a slow connection.
    func heard() { heardAt.withLock { $0 = clock.now() } }

    /// Runs until the line is silent for too long, or it is cancelled.
    func beat() async {
        var next = clock.now()
        while !Task.isCancelled {
            let silent = heardAt.withLock { $0 }.advanced(by: Self.silence), now = clock.now()
            guard now < silent else { return line.giveUp() }
            if now >= next {
                line.say(RemoteFrame(kind: .alive))
                next = now.advanced(by: Self.pause)
            }
            guard (try? await clock.sleep(min(next, silent))) != nil else { return }
        }
    }
}
