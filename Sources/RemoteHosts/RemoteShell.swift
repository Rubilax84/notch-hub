import Foundation

/// Runs one command after the other on other computers, for what has to be set up there.
public protocol RemoteShell: Sendable {
    /// `input` is all that the command can read. Being cancelled ends it.
    func run(_ command: RemoteCommand, on host: RemoteHost, input: Data, within limit: Duration) async -> RemoteAnswer
}

public enum RemoteAnswer: Equatable, Sendable {
    /// What it printed until its end.
    case said(Data, LineEnding)
    /// It took too long, or said more than anybody asked for. It may go on there for a while.
    case givenUp
}
