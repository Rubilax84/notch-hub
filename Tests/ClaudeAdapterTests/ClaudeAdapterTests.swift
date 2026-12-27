@testable import ClaudeAdapter
import Core
import Foundation
import Testing

private struct FakeProcesses: ProcessInspecting {
    var starts: [Int32: Date]
    func startTime(of processID: Int32) -> Date? { starts[processID] }
}

/// 2026-12-27 15:04:15 UTC
private let start = Date(timeIntervalSince1970: 1_798_383_855)

private final class TemporaryFolder {
    let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    init() throws { try FileManager.default.createDirectory(at: url.appending(path: "sessions"), withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: url) }
    var sessions: URL { url.appending(path: "sessions", directoryHint: .isDirectory) }
    func write(_ name: String, _ text: String) throws { try Data(text.utf8).write(to: sessions.appending(path: name)) }
}

private func json(pid: Int32 = 7, id: String = "s", status: String? = "busy", name: String? = "Title", procStart: String? = "Sun Dec 27 15:04:15 2026", extra: String = "") -> String {
    let optional = [("status", status), ("name", name), ("procStart", procStart)].compactMap { key, value in value.map { "\"\(key)\":\"\($0)\"," } }
    return "{\(optional.joined())\(extra)\"pid\":\(pid),\"sessionId\":\"\(id)\",\"cwd\":\"/Users/me/work/shop\"}"
}

struct SessionFolderReaderTests {
    private func read(_ file: String, _ text: String, starts: [Int32: Date] = [7: start], previous: [Session] = []) throws -> [Session] {
        let folder = try TemporaryFolder()
        try folder.write(file, text)
        let reader = SessionFolderReader(folder: folder.sessions, processes: FakeProcesses(starts: starts))
        let url = try #require(try FileManager.default.contentsOfDirectory(at: folder.sessions, includingPropertiesForKeys: nil).first)
        return Array(reader.read(previous: Dictionary(uniqueKeysWithValues: previous.map { (url, $0) })).values)
    }

    @Test(arguments: [("busy" as String?, Session.Activity.working), ("waiting", .waiting), ("idle", .idle), ("new-word", .unknown), (nil, .unknown)])
    func readsStatus(status: String?, activity: Session.Activity) throws {
        #expect(try read("7.json", json(status: status)).map(\.activity) == [activity])
    }

    @Test func readsTheRest() throws {
        let session = try #require(try read("7.json", json(extra: "\"startedAt\":1000,\"updatedAt\":2000,\"statusUpdatedAt\":3000,")).first)
        #expect(session.id == "s" && session.name == "Title" && session.processID == 7)
        #expect(session.folder.lastPathComponent == "shop")
        #expect(session.since == Date(timeIntervalSince1970: 3))
    }

    @Test(arguments: [("\"startedAt\":1000,\"updatedAt\":2000,", 2.0), ("\"startedAt\":1000,", 1.0), ("", 0.0)])
    func fallsBackToAnOlderTime(extra: String, seconds: Double) throws {
        #expect(try read("7.json", json(extra: extra)).first?.since == Date(timeIntervalSince1970: seconds))
    }

    @Test(arguments: [nil, "", "  "] as [String?])
    func namesAnUntitledSessionByItsFolder(name: String?) throws {
        #expect(try read("7.json", json(name: name)).first?.name == "shop")
    }

    @Test(arguments: [
        ("local_ab-12", "claude://claude.ai/epitaxy/local_ab-12"), ("last", nil), ("local_a&source=x", nil), ("local_a/../new", nil), ("local_", nil), ("", nil),
        ("local_" + String(repeating: "a", count: 65), nil),
    ] as [(String, String?)])
    func linksToASessionOfTheClaudeApp(id: String, link: String?) throws {
        #expect(try read("7.json", json(extra: "\"hostSessionId\":\"\(id)\",")).first?.link?.absoluteString == link)
    }

    @Test func aTerminalSessionHasNoLink() throws {
        #expect(try #require(try read("7.json", json()).first).link == nil)
    }

    @Test func leavesOutADeadProcess() throws {
        #expect(try read("7.json", json(), starts: [:]).isEmpty)
    }

    @Test func leavesOutAReusedProcessID() throws {
        #expect(try read("7.json", json(), starts: [7: start.addingTimeInterval(60)]).isEmpty)
    }

    @Test func readsAPaddedDay() throws {
        let january = Date(timeIntervalSince1970: 1_798_983_855) // 2027-01-03 13:44:15 UTC
        let text = json(procStart: "Sun Jan  3 13:44:15 2027")
        #expect(try read("7.json", text, starts: [7: january]).count == 1)
        #expect(try read("7.json", text, starts: [7: start]).isEmpty)
    }

    @Test(arguments: [nil, "yesterday"] as [String?])
    func trustsALiveProcessWithoutAReadableStart(procStart: String?) throws {
        #expect(try read("7.json", json(procStart: procStart)).count == 1)
    }

    @Test(arguments: ["7.abc.key", "notes.json", "7.txt"])
    func ignoresOtherFiles(name: String) throws {
        #expect(try read(name, json()).isEmpty)
    }

    @Test func keepsTheLastStateOfAHalfWrittenFile() throws {
        let last = Session(id: "s", name: "Old", folder: URL(filePath: "/tmp"), activity: .working, since: start, processID: 7)
        #expect(try read("7.json", "{\"pid\":7,", previous: [last]) == [last])
        #expect(try read("7.json", "{\"pid\":7,", starts: [:], previous: [last]).isEmpty)
        #expect(try read("7.json", "{\"pid\":7,").isEmpty)
    }

    @Test func aMissingFolderIsEmpty() {
        let reader = SessionFolderReader(folder: URL(filePath: "/nowhere/at/all"), processes: FakeProcesses(starts: [:]))
        #expect(reader.read(previous: [:]).isEmpty)
    }
}

@Suite(.timeLimit(.minutes(1)))
struct ClaudeSessionSourceTests {
    @Test func followsFilesAndExitsAcrossFolders() async throws {
        let first = try TemporaryFolder(), second = try TemporaryFolder()
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sleep")
        process.arguments = ["60"]
        try process.run()
        defer { process.terminate() }
        let pid = process.processIdentifier
        let mine = ProcessInfo.processInfo.processIdentifier
        try first.write("\(pid).json", json(pid: pid, id: "a", procStart: nil))

        var updates = ClaudeSessionSource(configFolders: [first.url, second.url]).snapshots().makeAsyncIterator()
        #expect(await updates.next()?.map(\.id) == ["a"])

        try second.write("\(mine).json", json(pid: mine, id: "b", status: "idle", procStart: nil))
        #expect(await updates.next()?.map(\.id) == ["a", "b"])

        try second.write("\(mine).json", json(pid: mine, id: "b", status: "waiting", procStart: nil))
        #expect(await updates.next()?.last?.activity == .waiting)

        // The same state written again is no news: the next element is already the end of the process.
        try second.write("\(mine).json", json(pid: mine, id: "b", status: "waiting", procStart: nil))
        try await Task.sleep(for: .milliseconds(600))

        process.terminate() // its file stays
        #expect(await updates.next()?.map(\.id) == ["b"])
    }
}

struct SystemProcessInspectorTests {
    @Test func knowsThisProcess() throws {
        let me = ProcessInfo.processInfo.processIdentifier
        let started = try #require(SystemProcessInspector().startTime(of: me))
        #expect(started < .now && started > .now.addingTimeInterval(-3600))
        #expect(SystemProcessInspector().parent(of: me) == getppid())
    }

    @Test(arguments: [Int32(-1), 0, 99_999_999])
    func knowsNoSuchProcess(pid: Int32) {
        #expect(SystemProcessInspector().startTime(of: pid) == nil)
    }

    @MainActor @Test func findsNoAppAboveLaunchd() {
        #expect(SessionOpener().owner(of: 1) == nil)
    }
}

struct ClaudeConfigFoldersTests {
    @Test func findsProfilesWithSessions() throws {
        let home = try TemporaryFolder().url
        for path in [".claude/sessions", ".claude-work/sessions", ".claude-empty", ".claudette/sessions", "other/sessions"] {
            try FileManager.default.createDirectory(at: home.appending(path: path), withIntermediateDirectories: true)
        }
        defer { try? FileManager.default.removeItem(at: home) }
        #expect(ClaudeConfigFolders.find(in: home).map(\.lastPathComponent) == [".claude", ".claude-work"])
        #expect(ClaudeConfigFolders.find(in: URL(filePath: "/nowhere")).isEmpty)
    }
}
