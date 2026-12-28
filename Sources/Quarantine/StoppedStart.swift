import Foundation

/// An agent that the user has started and that waits, since what it would read could make it do harm. All texts are safe to show.
public struct StoppedStart: Identifiable, Equatable, Sendable {
    public struct File: Equatable, Sendable {
        public let place: String
        /// All that was found in it: a yes is to the whole file.
        public let findings: [QuarantinedThing.Finding]
        public init(place: String, findings: [QuarantinedThing.Finding]) { (self.place, self.findings) = (place, findings) }
    }

    /// Another one each time it is asked.
    public let id: UUID
    public let agent: String
    public let folder: String
    public let files: [File]

    public init(id: UUID, agent: String, folder: String, files: [File]) { (self.id, self.agent, self.folder, self.files) = (id, agent, folder, files) }
}

public enum StartEvent: Equatable, Sendable {
    case asks(StoppedStart)
    /// Nobody waits for the answer any more.
    case over(StoppedStart.ID)
}

/// Whoever holds an agent back until the user has answered.
public protocol StartKeeper: Sendable {
    /// For one listener. One start at a time; without a listener none is asked about.
    func starts() -> AsyncStream<StartEvent>
    /// Whether the files are trusted as they were shown and the agent may start.
    func answer(_ id: StoppedStart.ID, isTrusted: Bool) async
}
