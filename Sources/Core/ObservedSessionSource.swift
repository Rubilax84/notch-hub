/// Shows each list to `observer` before passing the report on, so that one scan serves two readers.
/// A session that can no longer be read is not in the list: whoever waits for it is to stop, not to guess.
public struct ObservedSessionSource<Base: SessionSource>: SessionSource {
    private let base: Base
    private let observer: @Sendable ([Session]) async -> Void

    public init(_ base: Base, observer: @escaping @Sendable ([Session]) async -> Void) {
        self.base = base
        self.observer = observer
    }

    public var source: AgentSource { base.source }

    public func reports() -> AsyncStream<SourceReport> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task { [base, observer] in
                for await report in base.reports() {
                    await observer(report.sessions)
                    continuation.yield(report)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
