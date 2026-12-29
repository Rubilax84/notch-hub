import Foundation

/// Turns where the pointer is into what the hub has to know: that it has come to rest, or has left.
@MainActor
final class PointerRest {
    struct Delays {
        /// The pointer crosses the notch on its way to a display above; only a stop opens it.
        var rest = Duration.milliseconds(140)
        /// On words that a click opens there has to be time for the click, before the hub takes their place.
        var restOnWords = Duration.milliseconds(900)
        var leave = Duration.milliseconds(300)
    }

    private let delays: Delays
    private let tell: (NotchEvent) -> Void
    private var isInside = false, isOnWords = false
    private var timer: Task<Void, Never>?

    init(_ delays: Delays, tell: @escaping (NotchEvent) -> Void) { (self.delays, self.tell) = (delays, tell) }

    func moved(isInside: Bool) {
        self.isInside = isInside
        if !isInside { isOnWords = false } // the words may be gone without a word
        wait()
    }

    func moved(isOnWords: Bool) {
        guard isOnWords != self.isOnWords else { return }
        self.isOnWords = isOnWords
        if isInside { wait() }
    }

    func stop() { timer?.cancel() }

    private func wait() {
        timer?.cancel()
        let (delay, event) = isInside ? (isOnWords ? delays.restOnWords : delays.rest, NotchEvent.pointerRested) : (delays.leave, .pointerLeft)
        timer = Task { [tell] in
            try? await Task.sleep(for: delay)
            if !Task.isCancelled { tell(event) }
        }
    }
}
