import Foundation

/// The last word of each session that a turn of it was stopped, to be joined with the end of that very turn. Either may be told first.
struct StopNotes {
    /// The agent says it as the turn ends, so hardly ever before the end that a list tells: only as far as two ways of a message differ.
    /// Whoever goes on at once begins the next turn before the word is here, and that one must not be taken for the stopped one.
    static let early: TimeInterval = 0.5
    /// A Mac with much to do is slow to start the program that brings the word.
    static let late: TimeInterval = 5
    static let most = 64

    private var notes: [Session.ID: TurnStop] = [:]

    mutating func add(_ stop: TurnStop) {
        notes[stop.session] = stop
        if notes.count > Self.most, let oldest = notes.values.min(by: { $0.moment < $1.moment }) { notes[oldest.session] = nil }
    }

    /// Why the turn that ended then was stopped, `nil` for one that nobody has said that of.
    func cause(of session: Session.ID, ended: Date) -> StopCause? {
        notes[session].flatMap { (-Self.early...Self.late).contains($0.moment.timeIntervalSince(ended)) ? $0.cause : nil }
    }

    mutating func forget(_ session: Session.ID) { notes[session] = nil }
}
