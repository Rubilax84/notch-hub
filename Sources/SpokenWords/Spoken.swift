/// What may be said aloud of something that has come to be so. The module that tells of the thing makes it, for it alone knows what is so.
///
/// Nothing that somebody else has written is ever in it: no question, title, command line, path or message, only words of our own and names
/// that are a `SpokenName`.
public struct Spoken: Sendable {
    /// What kind of thing it is, as the settings have a switch for it. Whoever speaks of another kind names it.
    public struct Topic: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }

        /// Somebody waits for the user. It is not held back for having said something just before.
        public static let needed = Topic(rawValue: "needed")
        public static let failed = Topic(rawValue: "failed")
        public static let done = Topic(rawValue: "done")
        public static let news = Topic(rawValue: "news")
    }

    /// How several of a kind are counted, after the number: "agent needs you", "agents need you".
    public struct Crowd: Equatable, Sendable {
        public let one: String
        public let many: String
        public init(one: String, many: String) { (self.one, self.many) = (one, many) }
    }

    public let topic: Topic
    /// Whom or what it is about. Of a card and of something that has happened with one topic and one subject only one is said. `nil`: of nothing else.
    public var subject: String?
    public let crowd: Crowd?
    /// Finds out what the sentence needs and nobody knows yet. Called once, when it has just come to be so and is to be said.
    public let gather: @MainActor @Sendable () -> Void
    /// The sentence as it is true now, asked for when it is to be said. `nil` when there is nothing to say of it any more.
    public let phrase: @MainActor @Sendable () -> SpokenPhrase?

    public init(
        _ topic: Topic, of subject: String? = nil, crowd: Crowd? = nil, gather: @escaping @MainActor @Sendable () -> Void = {},
        phrase: @escaping @MainActor @Sendable () -> SpokenPhrase?
    ) {
        (self.topic, self.subject, self.crowd, self.gather, self.phrase) = (topic, subject, crowd, gather, phrase)
    }
}

/// What the sentence says may change each second, and nothing is drawn or told anew for that.
extension Spoken: Equatable {
    public static func == (a: Self, b: Self) -> Bool { (a.topic, a.subject, a.crowd) == (b.topic, b.subject, b.crowd) }
}

/// A sentence or two in English, with names and without.
public struct SpokenPhrase: Equatable, Sendable {
    public let named: String
    /// The same for whoever wants no names said. It is right by itself.
    public let bare: String

    public init(named: String, bare: String) { (self.named, self.bare) = (named, bare) }

    /// "Claude is done, in shop." and "Claude is done.", each followed by `more`. `words` and `more` have no names but those of agents.
    public init(_ words: String, _ place: String?, then more: String? = nil) {
        let rest = more.map { " \($0)" } ?? ""
        self.init(named: [words, place].compactMap(\.self).joined(separator: ", ") + ".\(rest)", bare: "\(words).\(rest)")
    }

    public func text(withNames: Bool) -> String { withNames ? named : bare }
}
