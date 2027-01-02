import Foundation

/// The last words of each session that a turn of it was stopped, to be joined with the end of that very turn. Either may be told first.
struct StopNotes {
    /// The agent says it as the turn ends, so hardly ever before the end that a list tells: only as far as two ways of a message differ.
    /// Whoever goes on at once begins the next turn before the word is here, and that one must not be taken for the stopped one.
    static let early: TimeInterval = 0.5
    /// A Mac with much to do is slow to start the program that brings the word.
    static let late: TimeInterval = 5
    static let most = 64

    /// An error and an interruption are kept beside each other: which of them is about a turn is known only once its end is.
    private struct Place: Hashable {
        let session: Session.ID
        let isInterruption: Bool

        init(_ session: Session.ID, isInterruption: Bool) { (self.session, self.isInterruption) = (session, isInterruption) }
        init(_ stop: TurnStop) { self.init(stop.session, isInterruption: stop.cause == .interrupted) }
    }

    private var notes: [Place: TurnStop] = [:]

    mutating func add(_ stop: TurnStop) {
        notes[Place(stop)] = stop
        if notes.count > Self.most, let oldest = notes.values.min(by: { $0.moment < $1.moment }) { notes[Place(oldest)] = nil }
    }

    /// What was said of the turn that ended then, `nil` for one that nobody has said anything of. Of an error and an interruption the error:
    /// somebody may have to do something about it.
    func stop(of session: Session.ID, ended: Date) -> TurnStop? {
        [false, true].compactMap { notes[Place(session, isInterruption: $0)] }.first { (-Self.early...Self.late).contains($0.moment.timeIntervalSince(ended)) }
    }

    mutating func forget(_ session: Session.ID) {
        for isInterruption in [false, true] { notes[Place(session, isInterruption: isInterruption)] = nil }
    }
}
