import AppKit
@testable import ClaudeAdapter
import Core
import Foundation
import Synchronization
import SystemWatch
import Testing
import TestSupport

private struct FakeProcesses: ProcessInspecting {
    var starts: [Int32: Date]
    var parents: [Int32: Int32] = [:]
    func startTime(of processID: Int32) -> Date? { starts[processID] }
    var printing: Set<Int32> = []
    func parent(of processID: Int32) -> Int32? { parents[processID] }
    func wasStarted(_ processID: Int32, withAnyOf words: Set<String>) -> Bool { words == ["-p", "--print"] && printing.contains(processID) }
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
        var reader = SessionFolderReader(folder: folder.sessions, processes: FakeProcesses(starts: starts))
        let url = try #require(try FileManager.default.contentsOfDirectory(at: folder.sessions, includingPropertiesForKeys: nil).first)
        return Array(reader.read(previous: Dictionary(uniqueKeysWithValues: previous.map { (url, $0) })).sessions.values)
    }

    @Test(arguments: [("busy" as String?, Session.Activity.working), ("waiting", .waiting), ("idle", .idle), ("shell", .background), ("new-word", .unknown), (nil, .unknown)])
    func readsStatus(status: String?, activity: Session.Activity) throws {
        #expect(try read("7.json", json(status: status)).map(\.activity) == [activity])
    }

    @Test func readsTheRest() throws {
        let session = try #require(try read("7.json", json(extra: "\"startedAt\":1000,\"updatedAt\":2000,\"statusUpdatedAt\":3000,")).first)
        #expect(session.id == SessionID(source: .claude, value: "s") && session.name == "Title" && session.processID == 7)
        #expect(session.folder.lastPathComponent == "shop")
        #expect(session.since == Date(timeIntervalSince1970: 3))
    }

    @Test(arguments: [("\"startedAt\":1000,\"updatedAt\":2000,", 2.0), ("\"startedAt\":1000,", 1.0), ("", 0.0), ("\"startedAt\":-1e300,", 0.0), ("\"startedAt\":1e300,", 0.0)])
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

    /// Opening a pipe waits for whoever writes to it, and the list with it.
    @Test(.timeLimit(.minutes(1))) func aPipeOrALinkByThatNameIsPassedOver() throws {
        let folder = try TemporaryFolder()
        let pipe = folder.sessions.appending(path: "7.json").path(percentEncoded: false)
        #expect(mkfifo(pipe, 0o600) == 0)
        try folder.write("other.txt", json(pid: 8))
        try FileManager.default.createSymbolicLink(atPath: folder.sessions.appending(path: "8.json").path(percentEncoded: false), withDestinationPath: "other.txt")
        var reader = SessionFolderReader(folder: folder.sessions, processes: FakeProcesses(starts: [7: start, 8: start]))
        #expect(reader.read(previous: [:]).sessions.isEmpty)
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

    @Test func spacesAroundTheStartSayNothing() throws {
        let text = json(procStart: "  Sun Dec 27  15:04:15 2026 ")
        #expect(try read("7.json", text).count == 1)
        #expect(try read("7.json", text, starts: [7: start.addingTimeInterval(60)]).isEmpty)
    }

    /// The process is none that began another time: nobody can tell.
    @Test(arguments: [nil, "yesterday", "Sun Dec 27 15:04:15 2026 and more", "Sun Dec 27 15:04"] as [String?])
    func trustsALiveProcessWithoutAReadableStart(procStart: String?) throws {
        #expect(try read("7.json", json(procStart: procStart), starts: [7: start.addingTimeInterval(60)]).count == 1)
    }

    @Test(arguments: ["7.abc.key", "notes.json", "7.txt"])
    func ignoresOtherFiles(name: String) throws {
        #expect(try read(name, json()).isEmpty)
    }

    @Test func keepsTheLastStateOfAHalfWrittenFile() throws {
        let last = Session(id: SessionID(source: .claude, value: "s"), name: "Old", folder: URL(filePath: "/tmp"), activity: .working, since: start, processID: 7)
        #expect(try read("7.json", "{\"pid\":7,", previous: [last]) == [last])
        #expect(try read("7.json", "{\"pid\":7,", starts: [:], previous: [last]).isEmpty)
        #expect(try read("7.json", "{\"pid\":7,").isEmpty)
    }

    @Test func spellsOutWhatANameHides() throws {
        #expect(try read("7.json", json(name: "a\u{202E}b")).first?.name == "a⟨U+202E⟩b")
    }

    @Test func aMissingFolderIsEmpty() throws {
        let folder = try TemporaryFolder()
        try folder.write("7.json", json())
        for path in [URL(filePath: "/nowhere/at/all"), folder.sessions.appending(path: "7.json/deeper")] {
            var reader = SessionFolderReader(folder: path, processes: FakeProcesses(starts: [:]))
            let reading = reader.read(previous: [:])
            #expect(reading == FolderReading() && !reading.isFailing)
        }
    }

    @Test(arguments: ["sessions", ""])
    func aClosedFolderIsNotAnEmptyOne(closed: String) throws {
        let folder = try TemporaryFolder()
        try folder.write("7.json", json())
        let path = folder.url.appending(path: closed).path
        chmod(path, 0)
        defer { chmod(path, 0o700) }
        var reader = SessionFolderReader(folder: folder.sessions, processes: FakeProcesses(starts: [7: start]))
        let reading = reader.read(previous: [:])
        #expect(reading == FolderReading(isClosed: true) && reading.isFailing)
    }

    @Test func tellsWhichFilesItCannotUnderstand() throws {
        let folder = try TemporaryFolder()
        for name in ["7.json", "8.json", "9.json", "10.json"] { try folder.write(name, "{\"new\":1}") }
        try FileManager.default.setAttributes([.modificationDate: start.addingTimeInterval(-60)], ofItemAtPath: folder.sessions.appending(path: "9.json").path)
        let processes = FakeProcesses(starts: [7: start, 8: start, 9: start]) // 9 began after its file was written, 10 has ended
        var reader = SessionFolderReader(folder: folder.sessions, processes: processes)
        let reading = reader.read(previous: [:])
        #expect(reading.unreadable == [7, 8] && reading.sessions.isEmpty && reading.isFailing)
        try folder.write("8.json", json(pid: 8))
        let better = reader.read(previous: [:])
        #expect(better.unreadable == [7] && better.sessions.count == 1 && !better.isFailing)
    }

    /// 50 is the hub. 7 was started by it, 8 through another program, 9 by somebody else; the parent of 10 is gone.
    @Test func leavesOutWhatTheHubHasStartedItself() throws {
        let folder = try TemporaryFolder()
        let processes = FakeProcesses(
            starts: Dictionary(uniqueKeysWithValues: [7, 8, 9, 10, 50].map { ($0, start) }), parents: [7: 50, 8: 81, 81: 50, 50: 1, 9: 91, 91: 1]
        )
        var reader = SessionFolderReader(folder: folder.sessions, processes: processes, hub: 50)
        for pid in [Int32(7), 8, 9, 10, 50] { try folder.write("\(pid).json", json(pid: pid)) }
        #expect(Set(reader.read(previous: [:]).sessions.values.map(\.processID)) == [9, 10, 50])
        for pid in [7, 8] { try folder.write("\(pid).json", "{\"pid\":") }
        let halfWritten = reader.read(previous: [:])
        #expect(halfWritten.sessions.count == 3 && halfWritten.unreadable.isEmpty, "nor is it something that cannot be read")
    }
}

/// Processes that count how often somebody asks how they were started.
private final class AskedProcesses: ProcessInspecting {
    struct State { var starts: [Int32: Date], parents: [Int32: Int32] = [:], printing: Set<Int32> = [], asked: [Int32] = [] }
    let state: Mutex<State>
    init(_ state: State) { self.state = Mutex(state) }

    func startTime(of processID: Int32) -> Date? { state.withLock { $0.starts[processID] } }
    func parent(of processID: Int32) -> Int32? { state.withLock { $0.parents[processID] } }
    func wasStarted(_ processID: Int32, withAnyOf words: Set<String>) -> Bool {
        state.withLock {
            $0.asked.append(processID)
            return $0.printing.contains(processID)
        }
    }
}

struct SessionOriginsTests {
    @Test func eachProcessIsAskedAboutOnce() throws {
        let processes = AskedProcesses(.init(starts: [7: start, 8: start], parents: [7: 50], printing: [8]))
        var origins = SessionOrigins(processes: processes, hub: 50)
        for _ in 0..<3 {
            let found = (origins.origin(of: 7), origins.origin(of: 8)), mine = try #require(found.0), other = try #require(found.1)
            #expect(mine.isFromHub && !mine.isPrinting && mine.start == start && !other.isFromHub && other.isPrinting)
        }
        #expect(processes.state.withLock { $0.asked } == [7, 8])
    }

    @Test func anIdThatIsUsedAgainIsAnotherProcess() throws {
        let processes = AskedProcesses(.init(starts: [7: start], parents: [7: 50], printing: [7]))
        var origins = SessionOrigins(processes: processes, hub: 50)
        let first = origins.origin(of: 7)
        #expect(first?.isFromHub == true)
        processes.state.withLock { ($0.starts, $0.parents, $0.printing) = ([7: start + 60], [:], []) }
        let found = origins.origin(of: 7), later = try #require(found)
        #expect(!later.isFromHub && !later.isPrinting && later.start == start + 60)
        processes.state.withLock { $0.starts = [:] }
        let ended = origins.origin(of: 7)
        #expect(ended == nil)
    }

    /// Or each session there ever was would be remembered.
    @Test func whatHasNoFileIsForgotten() throws {
        let folder = try TemporaryFolder(), processes = AskedProcesses(.init(starts: [7: start, 8: start]))
        var reader = SessionFolderReader(folder: folder.sessions, processes: processes)
        func asked() -> [Int32] { processes.state.withLock { $0.asked.sorted() } }
        for pid in [Int32(7), 8] { try folder.write("\(pid).json", json(pid: pid)) }
        func count() -> Int { reader.read(previous: [:]).sessions.count }
        #expect([count(), count()] == [2, 2] && asked() == [7, 8])
        try FileManager.default.removeItem(at: folder.sessions.appending(path: "8.json"))
        #expect(count() == 1)
        try folder.write("8.json", json(pid: 8))
        #expect(count() == 2 && asked() == [7, 8, 8])
    }
}

struct SourceReportTests {
    private let session = Session(id: SessionID(source: .claude, value: "s"), name: "", folder: URL(filePath: "/tmp"), activity: .idle, since: start, processID: 7)
    private var some: FolderReading { FolderReading(sessions: [URL(filePath: "/a"): session], unreadable: [8]) }

    @Test func absentIsNothingAndFailingIsNot() {
        #expect(SourceReport([]) == .nothing)
        #expect(SourceReport([FolderReading(), FolderReading()]) == .nothing)
        #expect(SourceReport([FolderReading(unreadable: [8]), FolderReading()]) == .failing(.unreadable))
        #expect(SourceReport([FolderReading(isClosed: true)]) == .failing(.noAccess))
        #expect(SourceReport([some, FolderReading(unreadable: [9])]) == .sessions([session])) // the rest are shown
        #expect(SourceReport([some, FolderReading(isClosed: true)]) == .failing(.noAccess, showing: [session]))
    }

    @Test func theOrderIsTheSameEachTime() {
        let twice = [9, 7, 8].map { Session(id: session.id, name: "", folder: session.folder, activity: .idle, since: start, processID: $0) }
        let reading = FolderReading(sessions: Dictionary(uniqueKeysWithValues: twice.map { (URL(filePath: "/\($0.processID)"), $0) }))
        #expect(SourceReport([reading]).sessions.map(\.processID) == [7, 8, 9])
    }
}

struct PacedReaderTests {
    @Test func aFailingFolderIsReadLessAndLessOften() throws {
        let folder = try TemporaryFolder()
        try folder.write("7.json", "junk")
        var reader = PacedReader(SessionFolderReader(folder: folder.sessions, processes: FakeProcesses(starts: [7: start])))
        var now = DispatchTime(uptimeNanoseconds: 1_000_000_000)
        var pauses: [Double] = []
        for _ in 0..<7 {
            #expect(reader.read(at: now) == nil && reader.reading.isFailing)
            let later = reader.read(at: now)
            let again = try #require(later)
            #expect(reader.read(at: again - .nanoseconds(1000)) == again) // asking does not make it longer
            pauses.append(Double(again.uptimeNanoseconds - now.uptimeNanoseconds) / 1e9)
            now = again
        }
        #expect(pauses.map { ($0 * 100).rounded() / 100 } == [0.25, 0.5, 1, 2, 4, 8, 8])

        try folder.write("7.json", json())
        #expect(reader.read(at: now) == nil && reader.reading.sessions.count == 1)
        #expect(reader.read(at: now) == nil) // well again: no pause
        try FileManager.default.removeItem(at: folder.sessions.appending(path: "7.json"))
        #expect(reader.read(at: now) == nil && !reader.reading.isFailing)
        try folder.write("7.json", "junk")
        #expect(reader.read(at: now) == nil && reader.reading.isFailing)
        #expect(reader.read(at: now) == now + 0.25) // and the next failure begins with the shortest one
    }
}

/// Counts the looks at processes, one for each session file that is read.
private final class CountingProcesses: ProcessInspecting {
    private let count = Mutex(0)
    var looks: Int { count.withLock { $0 } }
    func startTime(of processID: Int32) -> Date? {
        count.withLock { $0 += 1 }
        return SystemProcessInspector().startTime(of: processID)
    }
    func parent(of processID: Int32) -> Int32? { SystemProcessInspector().parent(of: processID) }
    func wasStarted(_ processID: Int32, withAnyOf words: Set<String>) -> Bool { false }
}

@Suite(.timeLimit(.minutes(1)))
struct ClaudeSessionSourceTests {
    private let mine = ProcessInfo.processInfo.processIdentifier

    /// A home folder of a test's own.
    private final class Home {
        let url = FileManager.default.temporaryDirectory.appending(path: "home-" + UUID().uuidString, directoryHint: .isDirectory)
        init() throws { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
        deinit { try? FileManager.default.removeItem(at: url) }
        func make(_ path: String) throws { try FileManager.default.createDirectory(at: url.appending(path: path), withIntermediateDirectories: true) }
        func write(_ path: String, _ text: String) throws { try Data(text.utf8).write(to: url.appending(path: path)) }
        func remove(_ path: String) throws { try FileManager.default.removeItem(at: url.appending(path: path)) }
        func mode(_ path: String, _ mode: mode_t) { chmod(url.appending(path: path).path, mode) }
    }

    private func names(_ report: SourceReport?) -> [String]? { report?.sessions.map(\.id.value) }
    private func file(_ id: String, _ pid: Int32? = nil, status: String = "busy") -> String { json(pid: pid ?? mine, id: id, status: status, procStart: nil) }

    private func sleeper() throws -> Process {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sleep")
        process.arguments = ["60"]
        try process.run()
        return process
    }

    /// The tests stand for the hub, so what they start is not a session unless they say that they are not it.
    @Test func whatThisAppHasStartedIsNoSession() async throws {
        let home = try Home(), process = try sleeper()
        defer { process.terminate() }
        try home.make(".claude/sessions")
        try home.write(".claude/sessions/\(process.processIdentifier).json", file("a", process.processIdentifier))
        var updates = ClaudeSessionSource(home: home.url).reports().makeAsyncIterator()
        #expect(await updates.next() == .nothing)
        var strangers = ClaudeSessionSource(home: home.url, hub: 0).reports().makeAsyncIterator()
        #expect(names(await strangers.next()) == ["a"])
    }

    @Test func aFailureEndsWithTheProcessThatCausedIt() async throws {
        let home = try Home(), process = try sleeper()
        defer { process.terminate() }
        try home.make(".claude/sessions")
        try home.write(".claude/sessions/\(process.processIdentifier).json", "junk")
        var updates = ClaudeSessionSource(home: home.url, hub: 0).reports().makeAsyncIterator()
        #expect(await updates.next() == .failing(.unreadable))
        process.terminate() // no file changes
        #expect(await updates.next() == .nothing)
    }

    @Test func followsFilesAndExitsAcrossFolders() async throws {
        let home = try Home(), process = try sleeper()
        defer { process.terminate() }
        let pid = process.processIdentifier
        try home.make(".claude/sessions")
        try home.make(".claude-work/sessions")
        try home.write(".claude/sessions/\(pid).json", file("a", pid))

        var updates = ClaudeSessionSource(home: home.url, hub: 0).reports().makeAsyncIterator()
        #expect(names(await updates.next()) == ["a"])

        try home.write(".claude-work/sessions/\(mine).json", file("b", status: "idle"))
        let both = await updates.next()
        #expect(names(both) == ["a", "b"] && both?.sessions.map(\.profile) == [nil, "work"], "each with the login of its folder")

        try home.write(".claude-work/sessions/\(mine).json", file("b", status: "waiting"))
        #expect(await updates.next()?.sessions.last?.activity == .waiting)

        // The same state written again is no news: the next element is already the end of the process.
        try home.write(".claude-work/sessions/\(mine).json", file("b", status: "waiting"))
        try await Task.sleep(for: .milliseconds(600))

        process.terminate() // its file stays
        #expect(names(await updates.next()) == ["b"])
    }

    @Test func claudeMayComeAndGoWhileTheHubRuns() async throws {
        let home = try Home()
        try home.make("Documents")
        var updates = ClaudeSessionSource(home: home.url).reports().makeAsyncIterator()
        #expect(await updates.next() == .nothing)

        // As Claude does on its first start: the folder, and later the sessions in it.
        try home.make(".claude")
        try await Task.sleep(for: .milliseconds(300))
        try home.make(".claude/sessions")
        try await Task.sleep(for: .milliseconds(300))
        try home.write(".claude/sessions/\(mine).json", file("a"))
        #expect(names(await updates.next()) == ["a"])

        try home.make(".claude-new/sessions")
        try home.write(".claude-new/sessions/\(mine).json", file("b"))
        #expect(names(await updates.next()) == ["a", "b"])

        try home.remove(".claude-new")
        #expect(names(await updates.next()) == ["a"])
        try home.remove(".claude")
        #expect(await updates.next() == .nothing)
    }

    @Test func followsAConfigFolderThatIsALink() async throws {
        let home = try Home()
        try home.make("dotfiles/claude")
        try FileManager.default.createSymbolicLink(at: home.url.appending(path: ".claude"), withDestinationURL: home.url.appending(path: "dotfiles/claude"))
        var updates = ClaudeSessionSource(home: home.url).reports().makeAsyncIterator()
        #expect(await updates.next() == .nothing)
        try home.make("dotfiles/claude/sessions")
        try home.write("dotfiles/claude/sessions/\(mine).json", file("a"))
        #expect(names(await updates.next()) == ["a"])
    }

    @Test func filesNobodyUnderstandsAreAFailureUntilTheyAreUnderstood() async throws {
        let home = try Home()
        try home.make(".claude/sessions")
        try home.write(".claude/sessions/\(mine).json", #"{"format":3}"#)
        var updates = ClaudeSessionSource(home: home.url).reports().makeAsyncIterator()
        #expect(await updates.next() == .failing(.unreadable))
        // Changes too soon after a failure: they are looked at when the pause is over, without another change.
        try home.write(".claude/sessions/\(mine).json", file("a"))
        #expect(names(await updates.next()) == ["a"])
    }

    @Test func aClosedFolderDoesNotTouchAnOpenOne() async throws {
        let home = try Home()
        try home.make(".claude/sessions")
        try home.make(".claude-work/sessions")
        try home.write(".claude/sessions/\(mine).json", file("a", status: "idle"))
        try home.write(".claude-work/sessions/\(mine).json", file("b"))
        home.mode(".claude-work", 0)
        defer { home.mode(".claude-work", 0o700) }
        var updates = ClaudeSessionSource(home: home.url).reports().makeAsyncIterator()
        let first = await updates.next()
        guard case .failing(.noAccess, let rest) = first else { Issue.record("\(String(describing: first))"); return }
        #expect(rest.map(\.id.value) == ["a"])

        try home.write(".claude/sessions/\(mine).json", file("a", status: "waiting"))
        let second = await updates.next()
        guard case .failing(.noAccess, let news) = second else { Issue.record("\(String(describing: second))"); return }
        #expect(news.map(\.activity) == [.waiting])

        try await Task.sleep(for: .milliseconds(1500)) // until nothing is left to be looked at again
        home.mode(".claude-work", 0o700) // no event tells of it; the next change in the home folder does
        try await Task.sleep(for: .milliseconds(100))
        try home.write(".claude.json", "{}")
        let third = await updates.next()
        guard case .sessions(let all) = third else { Issue.record("\(String(describing: third))"); return }
        #expect(all.map(\.id.value) == ["a", "b"])
    }

    /// The home folder is never quiet. What goes on in it must not have the sessions read again.
    @Test func theRestOfTheHomeFolderReadsNothing() async throws {
        let home = try Home(), processes = CountingProcesses()
        try home.make(".claude/sessions")
        try home.make(".claude/projects")
        try home.make("Library/Caches")
        try home.write(".claude/sessions/\(mine).json", file("a"))
        var updates = ClaudeSessionSource(home: home.url, processes: processes).reports().makeAsyncIterator()
        #expect(names(await updates.next()) == ["a"])
        try await Task.sleep(for: .milliseconds(500)) // events of what was made before
        let before = processes.looks
        for index in 0..<50 {
            try home.write("Library/Caches/\(index)", "x")
            try home.write(".claude/projects/\(index).jsonl", "x")
            try home.write(".claude.json", "\(index)")
        }
        try await Task.sleep(for: .milliseconds(500))
        #expect(processes.looks == before)
        try home.write(".claude/sessions/\(mine).json", file("a", status: "idle"))
        #expect(await updates.next()?.sessions.first?.activity == .idle)
        #expect(processes.looks > before)
    }
}

@Suite(.timeLimit(.minutes(1)))
struct EntriesWatcherTests {
    @Test func hearsOnlyOfTheFoldersOwnList() async throws {
        let folder = try TemporaryFolder(), wakes = Mutex(0)
        let queue = DispatchQueue(label: "test")
        let watcher = EntriesWatcher(folder: folder.url, queue: queue) { wakes.withLock { $0 += 1 } }
        #expect(watcher != nil)
        for index in 0..<50 { try folder.write("\(index)", "x") } // one level down
        try await Task.sleep(for: .milliseconds(300))
        #expect(wakes.withLock { $0 } == 0)
        try FileManager.default.createDirectory(at: folder.url.appending(path: "new"), withIntermediateDirectories: false)
        #expect(await eventually { wakes.withLock { $0 } > 0 })
    }

    @Test func thereIsNothingToWatchInAMissingFolder() {
        #expect(EntriesWatcher(folder: URL(filePath: "/nowhere"), queue: .main) {} == nil)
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

    @Test func tellsWhoStartedWhomAsFarAsThereIsAnybody() {
        let processes = FakeProcesses(starts: [:], parents: [5: 4, 4: 3, 3: 1, 8: 9, 9: 8, 6: 0])
        #expect(Array(processes.lineage(of: 5)) == [5, 4, 3])
        #expect(Array(processes.lineage(of: 7)) == [7], "its parent is gone")
        #expect(Array(processes.lineage(of: 6)) == [6])
        #expect(Array(processes.lineage(of: 8)).count == 32, "a ring has no end of its own")
    }
}

struct ClaudeConfigFoldersTests {
    @Test func findsEveryProfile() throws {
        let home = try TemporaryFolder().url
        for path in [".claude/sessions", ".claude-work/sessions", ".claude-new", ".claudette/sessions", "other/sessions"] {
            try FileManager.default.createDirectory(at: home.appending(path: path), withIntermediateDirectories: true)
        }
        defer { try? FileManager.default.removeItem(at: home) }
        let found = ClaudeConfigFolders(home: home).sessionFolders()
        #expect(Dictionary(uniqueKeysWithValues: found.map { ($0.key.deletingLastPathComponent().lastPathComponent, $0.value) }) == [".claude": nil, ".claude-work": "work", ".claude-new": "new"])
        #expect(found.keys.allSatisfy { $0.lastPathComponent == "sessions" })
        #expect(ClaudeConfigFolders(home: URL(filePath: "/nowhere")).sessionFolders().isEmpty)
    }

    @Test func aFolderThatLoginsShareBelongsToNone() throws {
        let home = try TemporaryFolder().url, files = FileManager.default
        defer { try? files.removeItem(at: home) }
        try files.createDirectory(at: home.appending(path: ".claude/sessions"), withIntermediateDirectories: true)
        try files.createDirectory(at: home.appending(path: ".claude-work"), withIntermediateDirectories: true)
        try files.createSymbolicLink(at: home.appending(path: ".claude-work/sessions"), withDestinationURL: home.appending(path: ".claude/sessions"))
        let found = ClaudeConfigFolders(home: home).sessionFolders()
        #expect(found.count == 1 && found.values.first == ".claude · work")
    }

    @Test(arguments: [
        ("/Users/me/.claude", nil), ("/Users/me/.claude/", nil), ("", nil), ("/Users/me/x/../.claude", nil),
        ("/Users/me/.claude-work", "work"), ("/Users/me/.claude-work/", "work"),
        ("/Users/me/other", "/Users/me/other"), ("/Users/you/.claude", "/Users/you/.claude"), ("/srv/.claude-work", "/srv/.claude-work"),
    ] as [(String, String?)])
    func namesAProfile(folder: String, name: String?) {
        #expect(ClaudeConfigFolders(home: URL(filePath: "/Users/me")).profile(of: folder) == name)
    }
}

struct BackgroundSessionTests {
    /// As a plugin does that has Claude sum up what was said.
    @Test func oneInTheFolderForThrowingAwayIsInTheBackground() throws {
        let temporary = FileManager.default.temporaryDirectory.path(percentEncoded: false)
        for (cwd, isBackground) in [(temporary + "job-x", true), ("/private" + temporary + "job-x", true), ("/Users/me/work", false), ("/private/tmp/work", false)] {
            let text = #"{"pid":7,"sessionId":"a","cwd":"\#(cwd)","status":"busy"}"#
            #expect(try JSONDecoder().decode(SessionFile.self, from: Data(text.utf8)).session(of: .claude, isPrinting: false, temporaryFolders: [temporary]).isBackground == isBackground, "\(cwd)")
        }
    }

    @Test(arguments: [(nil, false, false), ("cli", false, false), ("claude-desktop", true, true), ("sdk-cli", false, true), ("sdk-ts", false, true)] as [(String?, Bool, Bool)])
    func aSessionStartedToPrintAnAnswerIsInTheBackground(entrypoint: String?, isPrinting: Bool, isBackground: Bool) throws {
        let folder = try TemporaryFolder()
        try folder.write("7.json", json(extra: entrypoint.map { "\"entrypoint\":\"\($0)\"," } ?? ""))
        let processes = FakeProcesses(starts: [7: start], printing: isPrinting ? [7] : [])
        var reader = SessionFolderReader(folder: folder.sessions, processes: processes)
        let reading = reader.read(previous: [:])
        #expect(reading.sessions.values.map(\.isBackground) == [isBackground])
    }
}
