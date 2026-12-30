/// Where figures come from. To be without its program is no failure of a source: then it has nothing to ask.
public protocol LimitSource: Sendable {
    /// What can be asked now, of the agents that somebody works with. It starts nothing and is quick, for it also answers whether there is anything to show at all.
    func questions() -> [LimitQuestion]
}

/// One program to start. It may take seconds, and ends soon after it is cancelled.
public struct LimitQuestion: Sendable {
    /// Whose limits it is about: also one that gives no figure has a name.
    public let owner: LimitOwner
    public let ask: @Sendable () async -> LimitAnswer

    public init(of owner: LimitOwner, ask: @escaping @Sendable () async -> LimitAnswer) {
        self.owner = owner
        self.ask = ask
    }
}

public enum LimitAnswer: Equatable, Sendable {
    /// Without a reading: whoever is signed in there has no limits.
    case told([LimitReading])
    /// It could not find out.
    case silent

    public var readings: [LimitReading] { if case .told(let readings) = self { readings } else { [] } }
}

/// Asks all sources, a few programs at a time.
public struct LimitSurvey: Sendable {
    static let atOnce = 3
    private let sources: [any LimitSource]

    public init(_ sources: [any LimitSource]) { self.sources = sources }

    /// Looks at files, so it stays off the main thread.
    @concurrent public func questions() async -> [LimitQuestion] { sources.flatMap { $0.questions() } }

    /// `hear` is called with each answer as it comes. After a cancellation nothing more is asked.
    public func ask(
        _ questions: [LimitQuestion], isolation: isolated (any Actor)? = #isolation, hear: (LimitOwner, LimitAnswer) -> Void
    ) async {
        await withTaskGroup(of: (LimitOwner, LimitAnswer).self) { group in
            var rest = questions[...]
            for question in rest.prefix(Self.atOnce) { _ = group.addTaskUnlessCancelled { (question.owner, await question.ask()) } }
            rest = rest.dropFirst(Self.atOnce)
            while let (owner, answer) = await group.next(isolation: isolation) {
                hear(owner, answer)
                if let question = rest.popFirst() { _ = group.addTaskUnlessCancelled { (question.owner, await question.ask()) } }
            }
        }
    }
}
