/// Where figures come from. To be without its program is no failure of a source: then it has nothing to ask.
public protocol LimitSource: Sendable {
    /// What can be asked now. It starts nothing and is quick, for it also answers whether there is anything to show at all.
    func questions() -> [LimitQuestion]
}

/// One program to start. It may take seconds, ends soon after it is cancelled, and tells nothing when it could not find out.
public struct LimitQuestion: Sendable {
    public let ask: @Sendable () async -> [LimitReading]
    public init(ask: @escaping @Sendable () async -> [LimitReading]) { self.ask = ask }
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
        _ questions: [LimitQuestion], isolation: isolated (any Actor)? = #isolation, hear: ([LimitReading]) -> Void
    ) async {
        await withTaskGroup(of: [LimitReading].self) { group in
            var rest = questions[...]
            for question in rest.prefix(Self.atOnce) { _ = group.addTaskUnlessCancelled { await question.ask() } }
            rest = rest.dropFirst(Self.atOnce)
            while let readings = await group.next(isolation: isolation) {
                hear(readings)
                if let question = rest.popFirst() { _ = group.addTaskUnlessCancelled { await question.ask() } }
            }
        }
    }
}
