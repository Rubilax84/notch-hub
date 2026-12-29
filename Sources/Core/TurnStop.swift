import Foundation
import Synchronization

/// Why a turn ended before its time, as far as somebody can do something about it. Kept with a result, by its name.
public enum StopCause: String, Codable, Equatable, Sendable, CaseIterable {
    case tooManyRequests, billing, signIn
    /// Anything else, also what nobody here has a word for.
    case other

    /// A later version may have kept one that this one does not know: all that was kept beside it is not to be lost for that.
    public init(from decoder: any Decoder) throws { self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .other }
}

/// An agent's word that a turn has just ended by an error and not by itself. The lists of sessions tell only that it has ended.
public struct TurnStop: Equatable, Sendable {
    public let session: Session.ID
    public let moment: Date
    public let cause: StopCause

    public init(session: Session.ID, moment: Date, cause: StopCause) { (self.session, self.moment, self.cause) = (session, moment, cause) }
}

/// Carries such words, wherever they come from, to whoever has the sessions at the time. While there is nobody they are dropped:
/// what ends then is not told of at all.
public final class TurnStops: Sendable {
    private let reader = Mutex<AsyncStream<TurnStop>.Continuation?>(nil)

    public init() {}

    public func tell(_ stop: TurnStop) { reader.withLock { $0 }?.yield(stop) }

    /// For one reader at a time: a later one takes the place of an earlier.
    public func stream() -> AsyncStream<TurnStop> {
        let (stream, next) = AsyncStream.makeStream(of: TurnStop.self, bufferingPolicy: .bufferingNewest(StopNotes.most))
        let last = reader.withLock { reader in
            defer { reader = next }
            return reader
        }
        last?.finish()
        return stream
    }
}
