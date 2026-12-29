import Foundation

/// What the user has seen and put away. It is not told again until something new happens to it: a module says by `what` how it stands with
/// a thing, and by `since` which time it is that it stands so. The module goes on showing it where all of its things are.
@MainActor
public final class PutAway {
    public struct Mark: Codable, Equatable, Sendable {
        public let id: String
        public let what: String
        /// `nil` where nobody tells: then the same again counts as new only after it was something else.
        public let since: Date?
        let on: Date
    }

    /// Nobody clears up after a thing of which nothing is heard any more.
    static let keeps: TimeInterval = 60 * 24 * 60 * 60

    public private(set) var marks: [Mark]
    private let save: ([Mark]) -> Void

    /// `save` keeps them over a new start of the app.
    public init(_ marks: [Mark] = [], save: @escaping ([Mark]) -> Void = { _ in }) {
        self.marks = marks
        self.save = save
    }

    public func put(_ id: String, _ what: String, since: Date? = nil, at now: Date) {
        set(marks.filter { $0.id != id || $0.what != what } + [Mark(id: id, what: what, since: since, on: now)])
    }

    public func has(_ id: String, _ what: String, since: Date? = nil) -> Bool {
        marks.contains { mark in
            guard mark.id == id, mark.what == what else { return false }
            return if let since, let seen = mark.since { since <= seen } else { true }
        }
    }

    /// `isOver`: it stands so no more, or is gone. Whoever cannot tell says no.
    public func forget(at now: Date, where isOver: (Mark) -> Bool) {
        set(marks.filter { now.timeIntervalSince($0.on) < Self.keeps && !isOver($0) })
    }

    /// All of it is told again.
    public func takeBack() { set([]) }

    private func set(_ latest: [Mark]) {
        guard latest != marks else { return }
        marks = latest
        save(latest)
    }
}
