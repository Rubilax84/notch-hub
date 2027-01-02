/// What goes to the phone at once: one thing that is told, and how many others there are.
public struct PhoneMessage: Equatable, Sendable {
    /// What the others are. The raw values are what the relay knows: relay/src/event.ts.
    public enum Rest: String, CaseIterable, Sendable { case agents, builds, reviews, others }

    /// More the relay does not take.
    static let mostMore = 9

    public let fact: PhoneFact
    public let more: Int
    public let rest: Rest

    public init(_ fact: PhoneFact, and others: [PhoneFact] = []) {
        let kinds = Set(others.map(\.rest))
        (self.fact, more, rest) = (fact, min(others.count, Self.mostMore), kinds.count > 1 ? .others : kinds.first ?? .agents)
    }

    private init(_ fact: PhoneFact, _ more: Int, _ rest: Rest) { (self.fact, self.more, self.rest) = (fact, more, rest) }

    /// With that alone that the user wants sent.
    public func telling(session: Bool, project: Bool, question: Bool) -> PhoneMessage {
        PhoneMessage(fact.telling(session: session, project: project, question: question), more, rest)
    }
}

private extension PhoneFact {
    var rest: PhoneMessage.Rest {
        switch thing {
        case .agent: .agents
        case .build: .builds
        case .review: .reviews
        case .start: .others
        }
    }
}
