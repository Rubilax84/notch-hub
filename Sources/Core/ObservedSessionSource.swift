/// Shows each list to `observer` before passing it on, so that one scan serves two readers.
public struct ObservedSessionSource<Base: SessionSource>: SessionSource {
    private let base: Base
    private let observer: @Sendable ([Session]) async -> Void

    public init(_ base: Base, observer: @escaping @Sendable ([Session]) async -> Void) {
        self.base = base
        self.observer = observer
    }

    public func snapshots() -> AsyncStream<[Session]> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task { [base, observer] in
                for await sessions in base.snapshots() {
                    await observer(sessions)
                    continuation.yield(sessions)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
