import Foundation

/// The app that sessions and requests come from. The user knows it by its name, and no two share one.
public struct AgentSource: Hashable, Sendable {
    public let name: String
    public init(name: String) { self.name = name }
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

/// A coding agent's session that is alive on this Mac.
public struct Session: Identifiable, Equatable, Sendable {
    public enum Activity: Equatable, Sendable {
        case working
        /// The agent has asked something and cannot go on alone.
        case waiting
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
    public let processID: Int32
    /// Opens this very session in the app it runs in, where that app has such a link.
    public let link: URL?
    /// Started by a program to have something done, and by nobody to talk to.
    public let isBackground: Bool

    public init(id: SessionID, name: String, folder: URL, activity: Activity, since: Date, processID: Int32, link: URL? = nil, isBackground: Bool = false) {
        self.id = id
        self.name = name
        self.folder = folder
        self.activity = activity
        self.since = since
        self.processID = processID
        self.link = link
        self.isBackground = isBackground
    }
}
