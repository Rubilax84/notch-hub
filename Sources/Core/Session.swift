import Foundation

/// The app that sessions and requests come from, and the computer it runs on. No two share both.
public struct AgentSource: Hashable, Sendable {
    public let name: String
    /// Another computer than this Mac, by the name the user has given it in the settings: never by one it says of itself.
    public let computer: String?

    public init(name: String, computer: String? = nil) {
        self.name = name
        self.computer = computer
    }
}

/// Two apps may give the same id to sessions of their own, so the app is a part of it.
public struct SessionID: Hashable, Sendable {
    public let source: AgentSource
    public let value: String

    public init(source: AgentSource, value: String) {
        self.source = source
        self.value = value
    }
}

/// A coding agent's session that is alive, on this Mac or on another computer.
public struct Session: Identifiable, Equatable, Sendable {
    public enum Activity: Equatable, Sendable {
        case working
        /// The agent has asked something and cannot go on alone.
        case waiting
        /// The agent has said what it had to say, and a command it has started still runs.
        case background
        case idle
        /// The source could not tell. Shown as such, never guessed.
        case unknown
    }

    public let id: SessionID
    public let name: String
    public let folder: URL
    public let activity: Activity
    /// When the session entered its present activity.
    public let since: Date
    /// On the computer of its source: for another one it says nothing about this Mac.
    public let processID: Int32
    /// Opens this very session in the app it runs in, where that app has such a link.
    public let link: URL?
    /// Started by a program to have something done, and by nobody to talk to.
    public let isBackground: Bool
    /// Which of the agent's logins it runs with: `nil` for the usual one, and where the source does not tell.
    public let profile: String?

    public init(id: SessionID, name: String, folder: URL, activity: Activity, since: Date, processID: Int32, link: URL? = nil, isBackground: Bool = false, profile: String? = nil) {
        self.id = id
        self.name = name
        self.folder = folder
        self.activity = activity
        self.since = since
        self.processID = processID
        self.link = link
        self.isBackground = isBackground
        self.profile = profile
    }
}
