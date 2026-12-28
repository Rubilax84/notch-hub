@testable import ClaudeAdapter
import Core
import Foundation
import RemoteHosts
import Testing
import TestSupport
import Transport

private let server = AgentSource(name: "Claude", computer: "dev-vm")

private func record(_ text: String, id: Int32 = 7, start: UInt64 = 5000, isPrinting: Bool = false) -> SessionRecord {
    SessionRecord(processID: id, isPrinting: isPrinting, start: start, contents: Data(text.utf8))
}

private func json(_ id: Int32 = 7, session: String = "s", cwd: String = "/home/dev/shop", procStart: String? = "5000", extra: String = "") -> String {
    #"{"pid":\#(id),"sessionId":"\#(session)","cwd":"\#(cwd)",\#(procStart.map { #""procStart":"\#($0)","# } ?? "")\#(extra)"status":"busy"}"#
}

struct RemoteSessionReaderTests {
    private func read(_ list: [SessionRecord]) -> SourceReport {
        var reader = RemoteSessionReader(source: server, temporaryFolder: "/tmp/")
        return reader.read(list)
    }

    @Test func readsThemAsSessionsOfThatComputer() throws {
        let session = try #require(read([record(json(extra: #""name":"a\u202eb","statusUpdatedAt":3000,"#))]).sessions.first)
        #expect(session.id == SessionID(source: server, value: "s") && session.id != SessionID(source: .claude, value: "s"))
        #expect(session.name == "a⟨U+202E⟩b" && session.activity == .working && session.since == Date(timeIntervalSince1970: 3) && session.processID == 7)
        #expect(session.folder.path(percentEncoded: false) == "/home/dev/shop/" && !session.isBackground)
    }

    @Test(arguments: [("5000", 1), ("4999", 0), (nil, 1), ("Sun Dec 27 15:04:15 2026", 1), ("-5000", 1)] as [(String?, Int)])
    func aFileOfAnEarlierProcessIsLeftOut(procStart: String?, count: Int) {
        let report = read([record(json(procStart: procStart))])
        #expect(report.sessions.count == count)
        #expect(report == .nothing || count == 1, "and is no failure")
    }

    @Test func tellsWhatWorksInTheBackground() {
        #expect(read([record(json(), isPrinting: true)]).sessions.map(\.isBackground) == [true])
        #expect(read([record(json(cwd: "/tmp/job"))]).sessions.map(\.isBackground) == [true])
        #expect(read([record(json(cwd: "/tmpfiles/job"))]).sessions.map(\.isBackground) == [false])
        #expect(read([record(json(cwd: FileManager.default.temporaryDirectory.path + "/job"))]).sessions.map(\.isBackground) == [false], "that is a folder of this Mac")
    }

    @Test(arguments: [
        "", "{}", "junk", json(8), json(session: String(repeating: "a", count: 4097)), json(cwd: "/" + String(repeating: "a", count: 4096)),
        json(extra: #""name":"\#(String(repeating: "a", count: 4097))","#),
        json(extra: #""x":\#(String(repeating: "[", count: 5000))\#(String(repeating: "]", count: 5000)),"#), json(extra: "\"x\":\"\0\","),
    ])
    func whatIsBeyondReasonIsNotRead(text: String) async {
        let report = await Task.detached { [self] in read([record(text)]) }.value // on the small stack of a shared thread
        #expect(report == .failing(.unreadable))
        #expect(read([record(text), record(json(9), id: 9)]).sessions.map(\.processID) == [9], "the rest are shown")
    }

    @Test func aHalfWrittenFileKeepsItsLastState() {
        var reader = RemoteSessionReader(source: server, temporaryFolder: "/tmp/")
        let first = reader.read([record(json())])
        #expect(reader.read([record(#"{"pid":7,"#)]) == first)
        #expect(reader.read([record("")]) == first) // also twice
        #expect(reader.read([record("", start: 6000)]) == .failing(.unreadable), "another process with the same id is another session")
        #expect(reader.read([record("")]) == .failing(.unreadable), "nor is the first one remembered for ever")
        #expect(reader.read([]) == .nothing)
    }

    @Test func theOrderIsTheSameEachTime() {
        let ids: [Int32] = [9, 7, 8]
        #expect(read(ids.map { record(json($0), id: $0) }).sessions.map(\.processID) == [7, 8, 9])
    }
}

@Suite(.timeLimit(.minutes(1)))
struct RemoteClaudeSessionsTests {
    @Test func aConnectionThatEndsTakesItsSessionsWithIt() async {
        let sessions = RemoteClaudeSessions(of: server)
        #expect(sessions.source == server)
        var reports = sessions.reports().makeAsyncIterator()
        for id in ["a", "b"] { // one connection after the other
            let (lists, tell) = AsyncStream.makeStream(of: [SessionRecord].self)
            let following = Task { await sessions.follow(lists) }
            tell.yield([record(json(session: id))])
            #expect(await reports.next()?.sessions.map(\.id.value) == [id])
            tell.finish()
            await following.value
            #expect(await reports.next() == .nothing)
        }
    }
}

struct RemoteDialectTests {
    @Test func readsARequestAsOneOfThatComputer() throws {
        let body = #"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/home/dev/shop","tool_name":"Bash","tool_input":{"command":"ls"}}"#
        let labels = ["CLAUDE_CODE_ENTRYPOINT": "cli", "CLAUDE_CONFIG_DIR": "/home/dev/.claude-work"]
        let there = ClaudeDialect(source: server, home: URL(filePath: "/home/dev", directoryHint: .isDirectory)).read(Envelope(body: Data(body.utf8), labels: labels))
        #expect(there.obstacle == nil && there.request.source == server && there.request.folder == "~/shop" && there.request.profile == "work")
        let here = ClaudeDialect().read(Envelope(body: Data(body.utf8), labels: labels))
        #expect(here.request.source == .claude && here.request.folder == "/home/dev/shop" && here.request.profile == "/home/dev/.claude-work")
    }
}
