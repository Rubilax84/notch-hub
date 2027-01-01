import Dispatch
import Synchronization

/// How playing ended. Whoever says so first is believed.
final class PlayEnd: Sendable {
    private static let open = 0, heard = 1, broken = 2

    private let state = Atomic(open)
    private let bell = DispatchSemaphore(value: 0)

    /// Without waiting, so the thread of the sound may say it.
    func tell(_ isHeard: Bool) {
        guard state.compareExchange(expected: Self.open, desired: isHeard ? Self.heard : Self.broken, ordering: .acquiringAndReleasing).exchanged else { return }
        bell.signal()
    }

    /// Whether it was heard to its end. Nobody saying anything for so many seconds is no end.
    func wait(_ seconds: Double) -> Bool { bell.wait(timeout: .now() + seconds) == .success && state.load(ordering: .acquiring) == Self.heard }
}
