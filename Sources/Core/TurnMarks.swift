import CryptoKit
import Foundation

/// Which turns were seen to end, which of them were stopped, and which of their results the user has put away. It is kept over a new start of the app,
/// and over a time in which nothing is heard of a server.
public struct TurnMarks {
    public struct Mark: Codable, Equatable, Sendable {
        /// Tells one session from another and names none.
        let id: String
        let ended: Date
        let isCleared: Bool
        /// Why it was stopped. `nil` as well for all that was kept before this was told.
        var cause: StopCause?
        /// When this was noted, by the clock of this Mac.
        let noted: Date
        /// Tells one server from another and names none. `nil` for this Mac, and for all that was kept before this was told.
        var computer: String?
    }

    /// Nobody tells when a session is over while the app does not run.
    static let keeps: TimeInterval = 30 * 24 * 60 * 60
    /// Of one computer: a server with many sessions does not push out those of this Mac.
    static let most = 200
    /// The end of the same turn is told by the clock of a server, less the way of the message, or as nearly as a file tells it.
    static let wobble: TimeInterval = 10

    private var marks: [Mark]
    private let keep: ([Mark]) -> Void
    /// Something is to be kept that is not yet.
    private var isNew = false

    /// `last` is what `keep` was given in the last run.
    public init(_ last: [Mark] = [], now: Date = .now, keep: @escaping ([Mark]) -> Void = { _ in }) {
        marks = last.filter { Self.isRecent($0, at: now) }
        self.keep = keep
    }

    /// The turn since which the session rests, where its result is still to be put away.
    func open(_ session: Session) -> Mark? { mark(of: session).flatMap { !$0.isCleared && isSame($0, session) ? $0 : nil } }

    /// The result was put away, and the same turn is told once more from its beginning. A turn that began after the other had ended is another one,
    /// however short it was.
    func isCleared(_ session: Session, workingSince began: Date) -> Bool {
        mark(of: session).map { $0.isCleared && isSame($0, session) && began <= $0.ended } ?? false
    }

    mutating func note(_ session: Session, ended: Date, isCleared: Bool, cause: StopCause? = nil, at now: Date) {
        let id = Self.id(session)
        if let old = marks.first(where: { $0.id == id }), old.ended == ended, old.isCleared == isCleared, old.cause == cause { return }
        let computer = session.id.source.computer.map { Self.hash([$0]) }
        var others = marks.filter { $0.id != id && Self.isRecent($0, at: now) }
        if others.count(where: { $0.computer == computer }) >= Self.most, let oldest = others.firstIndex(where: { $0.computer == computer }) { others.remove(at: oldest) }
        set(others + [Mark(id: id, ended: ended, isCleared: isCleared, cause: cause, noted: now, computer: computer)])
    }

    /// It works or waits again, so there is no result any more. What was put away is remembered: the same turn may be told again.
    mutating func reopen(_ session: Session) {
        guard let old = mark(of: session), !old.isCleared else { return }
        set(marks.filter { $0.id != old.id })
    }

    private func mark(of session: Session) -> Mark? {
        if marks.isEmpty { return nil }
        let id = Self.id(session)
        return marks.first { $0.id == id }
    }

    private static func isRecent(_ mark: Mark, at now: Date) -> Bool { now.timeIntervalSince(mark.noted) < keeps }
    private func isSame(_ mark: Mark, _ session: Session) -> Bool { abs(session.since.timeIntervalSince(mark.ended)) <= Self.wobble }

    private mutating func set(_ latest: [Mark]) {
        marks = latest
        isNew = true
    }

    /// Once for all that a list has changed: each time it is written to the settings.
    mutating func store() {
        guard isNew else { return }
        isNew = false
        keep(marks)
    }

    /// With its process: a session that has ended and is taken up again shows no result of before.
    private static func id(_ session: Session) -> String {
        hash([session.id.source.name, session.id.source.computer ?? "", session.id.value, String(session.processID)])
    }

    private static func hash(_ words: [String]) -> String {
        Data(SHA256.hash(data: Data(words.joined(separator: "\0").utf8)).prefix(12)).base64EncodedString()
    }
}
