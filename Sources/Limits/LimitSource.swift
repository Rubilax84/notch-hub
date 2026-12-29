/// Where figures come from. To be without its program is no failure of a source: then it has nothing to ask.
public protocol LimitSource: Sendable {
    /// What can be asked now, of the agents that somebody works with. It starts nothing and is quick, for it also answers whether there is anything to show at all.
    func questions() -> [LimitQuestion]
}

/// One program to start. It may take seconds, and ends soon after it is cancelled.
public struct LimitQuestion: Sendable {
    public let ask: @Sendable () async -> LimitAnswer
    public init(ask: @escaping @Sendable () async -> LimitAnswer) { self.ask = ask }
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
        _ questions: [LimitQuestion], isolation: isolated (any Actor)? = #isolation, hear: (LimitAnswer) -> Void
    ) async {
        await withTaskGroup(of: LimitAnswer.self) { group in
            var rest = questions[...]
            for question in rest.prefix(Self.atOnce) { _ = group.addTaskUnlessCancelled { await question.ask() } }
            rest = rest.dropFirst(Self.atOnce)
            while let answer = await group.next(isolation: isolation) {
                hear(answer)
                if let question = rest.popFirst() { _ = group.addTaskUnlessCancelled { await question.ask() } }
            }
        }
    }
}
