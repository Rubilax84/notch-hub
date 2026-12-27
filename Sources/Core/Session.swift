import Foundation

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

    public let id: String
    public let name: String
    public let folder: URL
    public let activity: Activity
    /// When the session entered its present activity.
    public let since: Date
    public let processID: Int32

    public init(id: String, name: String, folder: URL, activity: Activity, since: Date, processID: Int32) {
        self.id = id
        self.name = name
        self.folder = folder
        self.activity = activity
        self.since = since
        self.processID = processID
    }
}

/// Where sessions come from. Every element is the whole list, not a change to it.
public protocol SessionSource: Sendable {
    func snapshots() -> AsyncStream<[Session]>
}
