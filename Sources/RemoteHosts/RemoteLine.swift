import Foundation
import Transport

/// Opens lines to other computers.
public protocol RemoteLines: Sendable {
    /// `nil` when it cannot even be tried.
    func open(to host: RemoteHost) -> (any RemoteLine)?
}

/// Bytes to the helper on another computer and back, for as long as the connection holds.
public protocol RemoteLine: Sendable {
    /// The next piece, `nil` when there will be no more. For one reader. It is given no more than it asks for,
    /// so that a server that never stops talking fills nobody's memory.
    func read() async -> Data?
    /// Never waits: what is not taken at once is not sent later either.
    func send(_ bytes: Data) -> WriteOutcome
    /// Hangs up. From then on `read` gives `nil`.
    func end()
    /// The same for one that has said nothing for too long, although it is not over. The next one may be opened in another way.
    func giveUp()
    /// How it ended, once it has.
    func ending() async -> LineEnding
}

extension RemoteLine {
    /// Whoever does not take a message whole takes no other: the next one would be read as the rest of it.
    @discardableResult
    func say(_ frame: RemoteFrame) -> WriteOutcome {
        guard let bytes = frame.bytes else { return .nothing }
        let outcome = send(bytes)
        if outcome != .complete { end() }
        return outcome
    }
}

public enum LineEnding: Equatable, Sendable {
    /// The other computer was not reached, or the connection broke.
    case unreached(Obstacle?)
    /// What was started there has ended, with this code.
    case ended(code: Int32)
}
