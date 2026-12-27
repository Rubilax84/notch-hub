import Darwin

/// Waits for the next thing to happen to a program, without looking again and again.
final class ProgramEvents: Sendable {
    enum Event { case printed, ended, stopped, late }

    private let queue: Int32

    init?() {
        queue = kqueue()
        guard queue >= 0 else { return nil }
        _ = fcntl(queue, F_SETFD, FD_CLOEXEC)
        change(0, EVFILT_USER, EV_ADD)
    }

    deinit { close(queue) }

    /// From any thread, at any time, also before there is a program.
    func stop() { change(0, EVFILT_USER, 0, UInt32(NOTE_TRIGGER)) }

    func watch(_ child: ChildGroup) {
        // An end of output is told once, as printing is; the end of the program comes by itself.
        change(UInt(child.output), EVFILT_READ, EV_ADD | EV_CLEAR)
        if !change(UInt(child.id), EVFILT_PROC, EV_ADD | EV_ONESHOT, NOTE_EXIT) {
            change(1, EVFILT_USER, EV_ADD) // it is over already, and there is no more to be told of it
            change(1, EVFILT_USER, 0, UInt32(NOTE_TRIGGER))
        }
    }

    func next(until deadline: ContinuousClock.Instant) -> Event {
        while true {
            let left = max(ContinuousClock.now.duration(to: deadline), .zero)
            if left == .zero { return .late }
            var time = timespec(tv_sec: Int(left.components.seconds), tv_nsec: Int(left.components.attoseconds / 1_000_000_000))
            var event = kevent()
            let count = kevent(queue, nil, 0, &event, 1, &time)
            if count < 0, errno != EINTR { return .stopped }
            guard count > 0 else { continue }
            switch (Int32(event.filter), event.ident) {
            case (EVFILT_READ, _): return .printed
            case (EVFILT_USER, 0): return .stopped
            default: return .ended
            }
        }
    }

    @discardableResult
    private func change(_ id: UInt, _ filter: Int32, _ flags: Int32, _ what: UInt32 = 0) -> Bool {
        var change = kevent(ident: id, filter: Int16(filter), flags: UInt16(flags), fflags: what, data: 0, udata: nil)
        return kevent(queue, &change, 1, nil, 0, nil) == 0
    }
}
