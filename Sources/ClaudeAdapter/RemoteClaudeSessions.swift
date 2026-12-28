import Core
import Foundation
import HookRequests
import RemoteHosts

/// Claude Code's sessions on another computer, over all the connections to it, one after the other.
/// While there is none it has nothing to tell: what was going on there may be over.
public struct RemoteClaudeSessions: SessionSource {
    public let source: AgentSource
    private let temporaryFolder: String
    private let told: AsyncStream<SourceReport>
    private let tell: AsyncStream<SourceReport>.Continuation

    /// `temporaryFolder` is that of the other computer.
    public init(of source: AgentSource, temporaryFolder: String = "/tmp/") {
        self.source = source
        self.temporaryFolder = temporaryFolder
        (told, tell) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
    }

    /// For one reader.
    public func reports() -> AsyncStream<SourceReport> { told }

    /// Runs for as long as one connection brings lists.
    public func follow(_ lists: AsyncStream<[SessionRecord]>) async {
        var reader = RemoteSessionReader(source: source, temporaryFolder: temporaryFolder)
        for await list in lists { tell.yield(reader.read(list)) }
        tell.yield(.nothing)
    }
}

/// Reads one list after the other by the rules for the files on this Mac. The server is not trusted: what is beyond reason is not read.
struct RemoteSessionReader {
    private struct Process: Hashable {
        let id: Int32
        let start: UInt64
    }

    let source: AgentSource
    let temporaryFolder: String
    /// Stands in for a file caught halfway through being written.
    private var last: [Process: Session] = [:]

    init(source: AgentSource, temporaryFolder: String) {
        self.source = source
        self.temporaryFolder = temporaryFolder
    }

    mutating func read(_ list: [SessionRecord]) -> SourceReport {
        var sessions: [Process: Session] = [:], isSomeUnreadable = false
        for record in list {
            let process = Process(id: record.processID, start: record.start)
            if let file = SessionFile(record) {
                guard file.belongs(toProcessStartedAtTick: record.start) else { continue } // left by an earlier owner of the same id
                sessions[process] = file.session(of: source, isPrinting: record.isPrinting, temporaryFolder: temporaryFolder)
            } else if let session = last[process] {
                sessions[process] = session
            } else {
                isSomeUnreadable = true
            }
        }
        last = sessions
        return SourceReport(Array(sessions.values), isSomeUnreadable: isSomeUnreadable)
    }
}

private extension SessionFile {
    /// A path has no more room than this on Linux, and no name or id is as long.
    static let longest = 4096

    init?(_ record: SessionRecord) {
        guard JSONValue.isShallow(record.contents), let file = try? JSONDecoder().decode(Self.self, from: record.contents), file.pid == record.processID,
              [file.cwd, file.sessionId, file.name ?? ""].allSatisfy({ $0.utf8.count <= Self.longest })
        else { return nil }
        self = file
    }
}
