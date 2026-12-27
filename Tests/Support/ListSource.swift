import Core

extension AgentSource {
    public static let test = AgentSource(name: "Claude")
}

/// Says what it was given, one after the other, and ends.
public struct ListSource: SessionSource {
    public let source: AgentSource
    private let given: [SourceReport]

    public init(_ given: [SourceReport], source: AgentSource = .test) {
        self.given = given
        self.source = source
    }

    public init(lists: [[Session]], source: AgentSource = .test) { self.init(lists.map(SourceReport.sessions), source: source) }

    public func reports() -> AsyncStream<SourceReport> {
        AsyncStream { continuation in
            given.forEach { continuation.yield($0) }
            continuation.finish()
        }
    }
}
