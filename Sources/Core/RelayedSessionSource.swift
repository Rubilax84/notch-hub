/// Sessions of which somebody else brings lists, over one connection after the other. While there is none it has nothing to tell:
/// what was going on at the other end may be over.
public struct RelayedSessionSource: SessionSource {
    public let source: AgentSource
    private let told: AsyncStream<SourceReport>
    private let tell: AsyncStream<SourceReport>.Continuation

    public init(_ source: AgentSource) {
        self.source = source
        (told, tell) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
    }

    /// For one reader.
    public func reports() -> AsyncStream<SourceReport> { told }

    /// Runs for as long as one connection brings lists. `read` gives `nil` for one that has nothing new to tell.
    public func follow<List: Sendable>(_ lists: AsyncStream<List>, _ read: (List) -> SourceReport?) async {
        for await list in lists { read(list).map { _ = tell.yield($0) } }
        tell.yield(.nothing)
    }
}
