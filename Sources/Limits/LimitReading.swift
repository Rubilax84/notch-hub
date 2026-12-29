import Foundation
import VisibleText

/// Whose allowance it is: an agent's, for one of its logins. Every source calls them by the same names, or they would be two.
public struct LimitOwner: Hashable, Sendable {
    public let agent: String
    /// `nil` for the login that the agent uses when it is told of no other.
    public let profile: String?

    public init(agent: String, profile: String? = nil) {
        self.agent = agent
        self.profile = profile?.visibleInLine // the name of a folder can be anything
    }
}

/// An allowance that holds for a time and then starts anew.
public struct LimitWindow: Hashable, Sendable {
    public static let week = 7 * 24 * 60

    /// How long it holds.
    public let minutes: Int
    /// The models that share it, `nil` for all of the agent's.
    public let models: String?
    /// How much of it is used, 0 to 100. It is 100 only when nothing is left.
    public let percent: Int
    /// When it starts anew, `nil` where that was not told.
    public let resets: Date?

    /// `nil` for a window that cannot be: what is not understood is left out, never guessed.
    public init?(minutes: Int, models: String? = nil, percent: Double, resets: Date?) {
        guard minutes > 0, percent >= 0 else { return nil } // not a number is not above 0 either
        self.minutes = minutes
        self.models = models?.visibleInLine
        self.percent = percent >= 100 ? 100 : min(Int(percent.rounded()), 99)
        self.resets = resets
    }

    /// A week or more. The others are over the same day.
    public var isLong: Bool { minutes >= Self.week }
    /// Near enough to its end to be told about.
    public var isNear: Bool { percent >= 90 }

    func isCurrent(at now: Date) -> Bool { resets.map { $0 > now } ?? true }

    /// The fuller one. Of two as full, the one that lasts longer: it is the one that holds the user up.
    public static func isLess(_ a: LimitWindow, _ b: LimitWindow) -> Bool {
        (a.percent, a.resets ?? .distantPast) < (b.percent, b.resets ?? .distantPast)
    }
}

/// What one source told about one owner.
public struct LimitReading: Equatable, Sendable {
    public let owner: LimitOwner
    public let windows: [LimitWindow]
    /// When the agent's own server counted it so, `nil` where the source does not tell.
    public let asOf: Date?

    public init(owner: LimitOwner, windows: [LimitWindow], asOf: Date?) {
        self.owner = owner
        self.windows = windows
        self.asOf = asOf
    }
}
