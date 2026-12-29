import Core
import Foundation
import HookRequests
import RemoteHosts

/// Claude Code's sessions on another computer, over all the connections to it.
public struct RemoteClaudeSessions: SessionSource {
    private let relay: RelayedSessionSource
    private let temporaryFolders: [String]

    /// `temporaryFolders` are those of the other computer: by default of Linux and of a Mac.
    public init(of source: AgentSource, temporaryFolders: [String] = ["/tmp/", "/var/folders/"]) {
        relay = RelayedSessionSource(source)
        self.temporaryFolders = temporaryFolders
    }

    public var source: AgentSource { relay.source }
    /// For one reader.
    public func reports() -> AsyncStream<SourceReport> { relay.reports() }

    /// Runs for as long as one connection brings lists.
    public func follow(_ lists: AsyncStream<SessionList>) async {
        var reader = RemoteSessionReader(source: source, temporaryFolders: temporaryFolders)
        await relay.follow(lists) { reader.read($0) }
    }
}

/// Reads one list after the other by the rules for the files on this Mac. The server is not trusted: what is beyond reason is not read.
struct RemoteSessionReader {
    private struct Process: Hashable {
        let id: Int32
        let start: UInt64
    }

    private struct Known {
        let session: Session
        let changedAt: Double
        let lag: Double
    }

    let source: AgentSource
    let temporaryFolders: [String]
    /// Stands in for a file caught halfway through being written.
    private var last: [Process: Known] = [:]

    init(source: AgentSource, temporaryFolders: [String]) {
        self.source = source
        self.temporaryFolders = temporaryFolders
    }

    mutating func read(_ list: SessionList) -> SourceReport {
        var known: [Process: Known] = [:], isSomeUnreadable = false
        for record in list.records {
            let process = Process(id: record.processID, start: record.start)
            if let file = SessionFile(record) {
                guard file.belongs(toProcessThereStartedAt: record.start) else { continue } // left by an earlier owner of the same id
                // No two messages take the same time. What has not changed there does not change here either.
                let lag = last[process].flatMap { $0.changedAt == file.changedAt ? $0.lag : nil } ?? list.lag
                let session = file.session(of: source, isPrinting: record.isPrinting, temporaryFolders: temporaryFolders, lag: lag)
                known[process] = Known(session: session, changedAt: file.changedAt, lag: lag)
            } else if let before = last[process] {
                known[process] = before
            } else {
                isSomeUnreadable = true
            }
        }
        last = known
        return SourceReport(known.values.map(\.session), isSomeUnreadable: isSomeUnreadable)
    }
}

private extension SessionFile {
    /// A path has no more room than this on Linux, nor on a Mac, and no name or id is as long.
    static let longest = 4096

    init?(_ record: SessionRecord) {
        guard JSONValue.isShallow(record.contents), let file = try? JSONDecoder().decode(Self.self, from: record.contents), file.pid == record.processID,
              [file.cwd, file.sessionId, file.name ?? ""].allSatisfy({ $0.utf8.count <= Self.longest })
        else { return nil }
        self = file
    }
}
