import Core
import Foundation

/// Finds the turns that end between two looks, and tells of those that an error has ended.
struct TurnEnds {
    /// Those whose turn is over, and whose reason for it could not be read yet.
    private var ended: Set<String> = []
    private let stopped: (TurnStop) -> Void

    init(stopped: @escaping (TurnStop) -> Void) { self.stopped = stopped }

    /// `false` while it cannot be read how the turn ended. Asked once for each end that is seen: one from before is in the marks of the app.
    mutating func follow(_ session: Session, after before: Session?, beside list: URL) -> Bool {
        let id = session.id.value
        guard session.activity == .idle else { return true }
        if let before, before.activity != .idle { ended.insert(id) }
        guard ended.contains(id) else { return true }
        let file = list.deletingLastPathComponent().appending(components: "conversations", id + ".db", directoryHint: .notDirectory)
        do {
            if let cause = try TurnEnding(file: file).stop() { stopped(TurnStop(session: session.id, moment: session.since, cause: cause)) }
        } catch .busy { return false } catch {} // in another format a turn is over, as before, and nobody knows why
        ended.remove(id)
        return true
    }

    /// Only these are open still.
    mutating func forget(except open: some Sequence<String>) { ended.formIntersection(open) }
}
