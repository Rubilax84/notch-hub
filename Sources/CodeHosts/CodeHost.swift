import Foundation
import VisibleText

/// Whom a host answers: one login of one host.
public struct CodeLogin: Hashable, Sendable {
    /// As people call it, such as "GitHub".
    public let host: String
    /// `nil` for the login that is used when none is named.
    public let profile: String?

    public init(host: String, profile: String? = nil) {
        self.host = host
        self.profile = profile?.visibleInLine // the name of a folder can be anything
    }
}

/// Where requests and builds come from: a host, asked for one login. It is only asked and never told to do anything.
public protocol CodeHost: Sendable {
    var login: CodeLogin { get }
    /// It may take seconds, and ends soon after it is cancelled.
    func look() async -> CodeAnswer
}

public enum CodeAnswer: Equatable, Sendable {
    case told(CodeReport)
    /// Nobody is signed in: a host less, and no failure.
    case signedOut
    /// It was asked too often. Before that moment it is not to be asked again; `nil` where it did not say.
    case refused(until: Date?)
    /// Too slow, out of reach, or not to be understood.
    case silent
}

/// The same for a part of what was asked.
public struct CodeRefusal: Equatable, Sendable {
    public let until: Date?
    public init(until: Date?) { self.until = until }
}

/// What a host told. A part that it could not tell is `nil`, which is not the same as an empty one.
public struct CodeReport: Equatable, Sendable {
    /// Requests of the user's own that are open.
    public var mine: [CodeItem]?
    /// Requests that wait for the user's review.
    public var asked: [CodeItem]?
    /// The last builds of main branches, where the last commit is the user's.
    public var builds: [CodeItem]?
    /// Something is missing, be it only within a part.
    public var isPartial: Bool
    /// The rest was not told, since it was asked too often.
    public var refusal: CodeRefusal?

    public init(mine: [CodeItem]?, asked: [CodeItem]?, builds: [CodeItem]?, isPartial: Bool = false, refusal: CodeRefusal? = nil) {
        self.mine = mine
        self.asked = asked
        self.builds = builds
        self.refusal = refusal
        self.isPartial = isPartial || mine == nil || asked == nil || builds == nil || refusal != nil
    }
}
