import Foundation

/// A client that has asked and waits.
public protocol Connection: Sendable {
    var id: UUID { get }
    /// Writes once, without trying again, and hangs up.
    func reply(_ payload: Data) async -> WriteOutcome
    /// Whose program it is by its signature. `nil`: nobody vouches for it. Takes some milliseconds.
    var signer: CodeSigner? { get }
    /// Hangs up without a word. Does nothing when the connection is over.
    func close()
}

extension Connection {
    public var signer: CodeSigner? { nil }
}

public enum WriteOutcome: Equatable, Sendable { case complete, partial, nothing }

public enum ServerEvent: Sendable {
    case received(any Connection, Data)
    /// The connection is over, whoever ended it. Always after its `received`.
    case closed(UUID)
}
