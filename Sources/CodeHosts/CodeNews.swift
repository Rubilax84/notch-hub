/// Where it is learned that asking is worth it, or is of no use. A relay for webhooks would be one more of these.
public protocol CodeNews: Sendable {
    /// Until there is a word, asking is of use.
    func signals() -> AsyncStream<CodeSignal>
}

public enum CodeSignal: Equatable, Sendable {
    /// Something may have changed, and asking is of use.
    case askNow
    /// Nobody would see it, or nobody can be reached: do not ask until the next `askNow`.
    case hold
}
