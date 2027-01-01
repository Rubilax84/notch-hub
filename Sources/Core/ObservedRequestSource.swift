/// Shows each event to `observer` before passing it on: one that is told of requests without having a say in them.
public struct ObservedRequestSource<Base: RequestSource>: RequestSource {
    private let base: Base
    private let observer: @Sendable (RequestEvent) -> Void

    public init(_ base: Base, observer: @escaping @Sendable (RequestEvent) -> Void) {
        self.base = base
        self.observer = observer
    }

    /// As many times as the base allows.
    public func events() -> AsyncStream<RequestEvent> {
        AsyncStream { continuation in
            let task = Task { [base, observer] in
                for await event in base.events() {
                    observer(event)
                    continuation.yield(event)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
