import Foundation

/// Why a turn ended before its time, as far as somebody can do something about it. Kept with a result, by its name.
public enum StopCause: String, Codable, Equatable, Sendable, CaseIterable {
    case tooManyRequests, billing, signIn
    /// Broken off, by the user or by anything else: `TurnStop.isByUser`.
    case interrupted
    /// Anything else, also what nobody here has a word for.
    case other

    /// A later version may have kept one that this one does not know: all that was kept beside it is not to be lost for that.
    public init(from decoder: any Decoder) throws { self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .other }
}

/// An agent's word that a turn has just ended, and not by itself: by an error, or broken off. The lists of sessions tell only that it has ended.
public struct TurnStop: Equatable, Sendable {
    public let session: Session.ID
    public let moment: Date
    public let cause: StopCause
    /// The user has broken it off: they know, and it leaves nothing to tell.
    public let isByUser: Bool

    public init(session: Session.ID, moment: Date, cause: StopCause, isByUser: Bool = false) {
        (self.session, self.moment, self.cause, self.isByUser) = (session, moment, cause, isByUser)
    }
}
