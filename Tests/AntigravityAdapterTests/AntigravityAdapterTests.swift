import Core
import Foundation
import SQLite3
import SystemWatch
import Testing
import TestSupport
@testable import AntigravityAdapter

/// The CLI's list as version 1.6.4 makes it, and a hand that writes into it.
final class FakeList {
    let file: URL
    private var list: OpaquePointer?

    init(in home: ScratchHome, table: String = "conversation_summaries") throws {
        file = try home.write(".gemini/antigravity-cli/conversation_summaries.db")
        sqlite3_open(file.path, &list)
        run("PRAGMA journal_mode = WAL")
        run("""
            CREATE TABLE \(table) (conversation_id text, title text NOT NULL DEFAULT "", preview text NOT NULL DEFAULT "", last_modified_time datetime NOT NULL,
            workspace_uris text NOT NULL, status text NOT NULL DEFAULT "", parent_conversation_id text NOT NULL DEFAULT "", not_fully_idle numeric NOT NULL DEFAULT false,
            non_top_level NUMERIC NOT NULL DEFAULT 0, has_waiting_steps NUMERIC NOT NULL DEFAULT 0, PRIMARY KEY (conversation_id))
            """)
    }

    deinit { sqlite3_close(list) }

    /// The last one to close it tidies its log away, as the CLI's own SQLite does. Apple's leaves the files there.
    func close() throws {
        run("PRAGMA wal_checkpoint(TRUNCATE)")
        sqlite3_close(list)
        list = nil
        for end in ["-wal", "-shm"] where FileManager.default.fileExists(atPath: file.path + end) { try FileManager.default.removeItem(atPath: file.path + end) }
    }

    func run(_ words: String) { #expect(sqlite3_exec(list, words, nil, nil, nil) == SQLITE_OK) }

    func put(_ id: String, title: String = "", places: String = #"["file:///work/my%20shop"]"#, status: String = "IDLE", waits: Int = 0, goesOn: Int = 0, nested: Int = 0, parent: String = "", changed: String = "2026-12-28 09:00:06.533411+00:00") {
        run("INSERT OR REPLACE INTO conversation_summaries (conversation_id, title, last_modified_time, workspace_uris, status, parent_conversation_id, not_fully_idle, non_top_level, has_waiting_steps) VALUES ('\(id)', '\(title)', '\(changed)', '\(places)', 'CASCADE_RUN_STATUS_\(status)', '\(parent)', \(goesOn), \(nested), \(waits))")
    }
}

struct AntigravityTests {
    private let home: ScratchHome
    private let list: FakeList
    private let programs = FakePrograms()
    init() throws { home = try ScratchHome(); list = try FakeList(in: home) }

    private func open(_ ids: String..., by process: Int32 = 7) throws {
        let locks = try ids.map { try home.write(".gemini/antigravity-cli/presence/\($0).lock") }
        programs.start("agy", RunningProgram(id: process, hasTerminal: true, started: .now), holding: locks + [list.file, home.url])
    }

    private func look() -> Look {
        var look = AntigravityLook(programs: programs)
        return look.look()
    }

    private func only() throws -> Session {
        let sessions = look().report.sessions
        #expect(sessions.count == 1)
        return try #require(sessions.first)
    }

    @Test func onlyOpenConversationsCount() throws {
        list.put("a", status: "RUNNING")
        try home.write(".gemini/antigravity-cli/presence/a.lock") // left behind
        #expect(look().report == .nothing && look().processes.isEmpty)
        programs.start("agy", RunningProgram(id: 6, hasTerminal: true, started: .now))
        #expect(look().report == .nothing && look().processes == [6])
        try open("a")
        #expect(try only().processID == 7)
        list.put("b", status: "RUNNING")
        programs.start("agy", RunningProgram(id: 8, hasTerminal: true, started: .now), holding: [try home.write(".gemini/antigravity-cli/presence/b.txt")])
        #expect(try only().id.value == "a", "only a lock tells of an open one")
    }

    @Test func tellsWhatTheListKnows() throws {
        list.put("a", title: " Fix\u{202E}it ", status: "RUNNING")
        try open("a")
        let session = try only()
        #expect(session.id == SessionID(source: .antigravity, value: "a") && session.name == "Fix⟨U+202E⟩it" && session.folder.path == "/work/my shop")
        #expect(session.link == nil && !session.isBackground && abs(session.since.timeIntervalSince1970 - 1_798_448_406.533) < 0.01)
    }

    @Test(arguments: [
        ("IDLE", 0, 0, Session.Activity.idle), ("IDLE", 0, 1, .working), ("RUNNING", 0, 1, .working), ("BUSY", 0, 0, .working), ("CANCELING", 0, 0, .working),
        ("RUNNING", 1, 1, .waiting), ("IDLE", 1, 0, .waiting), ("UNSPECIFIED", 0, 0, .unknown), ("NEW", 0, 1, .unknown),
    ])
    func howItIs(status: String, waits: Int, goesOn: Int, activity: Session.Activity) throws {
        list.put("a", status: status, waits: waits, goesOn: goesOn)
        try open("a")
        #expect(try only().activity == activity)
    }

    @Test func oneThatPrintsOrHasAParentIsInTheBackground() throws {
        list.put("a", nested: 1)
        list.put("b", parent: "a")
        list.put("c")
        try open("a", "b", "c")
        #expect(look().report.sessions.map(\.isBackground) == [true, true, false])
    }

    @Test(arguments: ["[]", "", "junk", #"["https://example.com/x"]"#, #"["relative"]"#])
    func withoutAFolderItIsAtHome(places: String) throws {
        list.put("a", places: places)
        try open("a")
        let session = try only()
        #expect(session.folder == FileManager.default.homeDirectoryForCurrentUser && session.name == session.folder.lastPathComponent)
    }

    @Test func oneThatIsNotInTheListYetIsNotShown() throws {
        try open("new")
        #expect(look().report == .nothing)
    }

    @Test func theTimeIsThatOfTheChange() throws {
        var time = Date(timeIntervalSince1970: 1_798_449_000), look = AntigravityLook(programs: programs) { time }
        list.put("a", changed: "0001-01-01 00:00:00+00:00")
        try open("a")
        #expect(look.look().report.sessions.first?.since == time, "a row that was never written")
        time += 60
        #expect(look.look().report.sessions.first?.since == time - 60)
        list.put("a", status: "RUNNING")
        #expect(look.look().report.sessions.first?.since == time)
        time += 60
        list.put("a", title: "Named", status: "RUNNING")
        #expect(look.look().report.sessions.first?.since == time - 60)
        list.put("b", changed: "2027-12-28 09:00:06+00:00")
        try open("b", by: 8)
        #expect(look.look().report.sessions.last?.since == time, "never in the future")
    }

    @Test func aListInTheOldModeIsBusyWhileItIsWritten() throws {
        list.put("a", status: "RUNNING")
        list.run("PRAGMA journal_mode = DELETE")
        var look = AntigravityLook(programs: programs)
        try open("a")
        #expect(look.look().report.sessions.count == 1)
        list.run("BEGIN EXCLUSIVE")
        let during = look.look()
        #expect(during.isIncomplete && during.report.sessions.map(\.activity) == [.working])
        programs.end(7)
        #expect(look.look().report == .nothing, "what is closed is not kept")
        list.run("COMMIT")
    }

    @Test func anotherFormatIsAFailure() throws {
        list.run("ALTER TABLE conversation_summaries RENAME COLUMN status TO state")
        try open("a")
        #expect(look().report == .failing(.unreadable) && !look().isIncomplete)
        try FileManager.default.removeItem(at: list.file)
        #expect(look().report == .failing(.unreadable))
        try home.write(".gemini/antigravity-cli/conversation_summaries.db", "junk that is no database at all, and long enough to be looked at as one")
        #expect(look().report == .failing(.unreadable))
    }

    /// Seen with 1.6.6: the CLI runs, holds a conversation, and there is no log beside its list.
    @Test func aListWhoseLogWasTidiedAwayIsReadAllTheSame() throws {
        list.put("a", title: "Checkout", status: "RUNNING")
        try list.close()
        #expect(!FileManager.default.fileExists(atPath: list.file.log.path))
        try open("a")
        #expect(try only().name == "Checkout" && only().activity == .working && !look().isIncomplete)
        #expect(!FileManager.default.fileExists(atPath: list.file.log.path), "nothing is left beside it")
    }

    @Test func whoeverBeginsToWriteMeanwhileIsWaitedFor() throws {
        list.put("a")
        try list.close()
        var asked = 0
        #expect(throws: OwnDatabase.Trouble.busy) { try ConversationList(database: OwnDatabase(file: list.file) { asked += 1; return asked > 1 }).read(["a"]) }
        #expect(asked == 2)
        #expect(throws: OwnDatabase.Trouble.unreadable, "there is a log, and it cannot be opened all the same") {
            try ConversationList(database: OwnDatabase(file: list.file) { true }).read(["a"])
        }
    }

    @Test func anotherFormatWithoutALogIsAFailureToo() throws {
        list.run("ALTER TABLE conversation_summaries RENAME COLUMN status TO state")
        try list.close()
        try open("a")
        #expect(look().report == .failing(.unreadable) && !look().isIncomplete)
    }

    @Test func aLinkInPlaceOfTheListIsNotFollowed() throws {
        list.put("a")
        try open("a")
        let moved = home.url.appending(path: "elsewhere.db")
        try FileManager.default.moveItem(at: list.file, to: moved)
        try FileManager.default.createSymbolicLink(at: list.file, withDestinationURL: moved)
        #expect(look().report == .failing(.unreadable))
    }

    @Test func theSourceTellsWhenItWaitsAndWhenItIsClosed() async throws {
        list.put("a", status: "RUNNING")
        try open("a")
        let source = AntigravitySessionSource(home: home.url, programs: programs), last = Last()
        #expect(source.source == .antigravity)
        let task = Task { for await report in source.reports() { await last.set(report) } }
        defer { task.cancel() }
        #expect(await eventually { await last.report?.sessions.first?.activity == .working })
        list.put("a", status: "RUNNING", waits: 1)
        #expect(await eventually { await last.report?.sessions.first?.activity == .waiting })
        for status in ["IDLE", "RUNNING", "IDLE"] { // it never closes its list meanwhile
            try await Task.sleep(for: .milliseconds(600))
            list.put("a", status: status)
            #expect(await eventually { await last.report?.sessions.first?.activity == (status == "IDLE" ? .idle : .working) })
        }
        programs.end(7)
        list.put("a")
        #expect(await eventually { await last.report == .nothing })
    }
}

private actor Last {
    private(set) var report: SourceReport?
    func set(_ report: SourceReport) { self.report = report }
}
