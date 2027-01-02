import Core
import Foundation
import SystemWatch
import Testing
import TestSupport
@testable import CodexAdapter

private let day = Date(timeIntervalSince1970: 1_798_448_400) // 2026-12-28 09:00:00 UTC

private func line(_ kind: String, at second: Int, _ extra: String = "") -> String {
    #"{"timestamp":"2026-12-28T09:00:\#(String(format: "%02d", second)).250Z","ordinal":1,"type":"event_msg","payload":{"type":"\#(kind)"\#(extra)}}"# + "\n"
}

private func head(_ id: String = "s1", source: String = #""cli""#, folder: String = "/work/shop") -> String {
    #"{"timestamp":"2026-12-28T09:00:00.500Z","ordinal":0,"type":"session_meta","payload":{"id":"\#(id)","cwd":"\#(folder)","originator":"codex-tui","source":\#(source),"base_instructions":{"text":"\#(String(repeating: "long ", count: 5000))"}}}"# + "\n"
}

struct RolloutTests {
    private let home: ScratchHome
    private let file: URL
    init() throws { home = try ScratchHome(); file = try home.write("sessions/2026/12/28/rollout-a.jsonl", head()) }

    private func read(_ text: String) throws -> Rollout {
        try home.append(text, to: file)
        var rollout = Rollout(file)
        rollout.readOn()
        return rollout
    }

    @Test func aSessionWithoutATurnRests() throws {
        let rollout = try read("")
        #expect(rollout.head == .init(id: "s1", folder: "/work/shop", source: "cli"))
        #expect(!rollout.isWorking && rollout.since == day + 0.5)
    }

    @Test(arguments: [("task_started", true), ("turn_started", true), ("task_complete", false), ("turn_complete", false), ("turn_aborted", false)])
    func theLastTurnTells(kind: String, isWorking: Bool) throws {
        let rollout = try read(line(isWorking ? "task_complete" : "task_started", at: 3) + line(kind, at: 7) + line("token_count", at: 9))
        #expect(rollout.isWorking == isWorking && abs(rollout.since.timeIntervalSince(day) - 7.25) < 0.01)
    }

    /// What is said may hold any text, also a line of such a file.
    @Test func whatWasSaidIsNoEvent() throws {
        let said = line("task_started", at: 5).dropLast().replacing("\"", with: "\\\"")
        let rollout = try read(#"{"timestamp":"2026-12-28T09:00:05.000Z","type":"response_item","payload":{"type":"message","text":"\#(said)"}}"# + "\n")
        #expect(!rollout.isWorking)
    }

    private func item(_ kind: String, at second: Int) -> String {
        #"{"timestamp":"2026-12-28T09:00:\#(String(format: "%02d", second)).250Z","type":"response_item","payload":{"type":"\#(kind)","output":"x"}}"# + "\n"
    }

    @Test func theLastResultIsThatOfWhateverWasAskedToBeDone() throws {
        #expect(try read(line("task_started", at: 1) + item("reasoning", at: 2)).lastResult == nil)
        let rollout = try read(item("function_call_output", at: 3) + item("custom_tool_call_output", at: 4) + item("function_call", at: 5) + line("an_output", at: 6))
        #expect(rollout.lastResult.map { abs($0.timeIntervalSince(day) - 4.25) < 0.01 } == true)
        #expect(rollout.isWorking && abs(rollout.since.timeIntervalSince(day) - 1.25) < 0.01)
    }

    /// Of a line only the beginning is looked at, and what is missing there changes nothing that was known.
    @Test(arguments: [
        #"{"type":"event_msg","payload":{"type":"task_complete"}}"#, #"{"timestamp":"soon","type":"event_msg","payload":{"type":"task_complete"}}"#, #"{"timestamp":"2026","#,
    ])
    func aLineWithoutAReadableTime(line text: String) throws {
        let rollout = try read(line("task_started", at: 5) + text + "\n")
        #expect(rollout.isWorking == !text.contains("task_complete") && abs(rollout.since.timeIntervalSince(day) - 5.25) < 0.01)
    }

    @Test(arguments: [#"{"timestamp":"2026-12-28T09:00:07.000Z","type":"event_msg","payload":{"type":"task_complete"#, #"{"timestamp":"2026-12-28T09:00:07.000Z","type":"other","payload":{"type":"task_complete"}}"#, ""])
    func otherLines(text: String) throws {
        let isCut = text.hasSuffix("task_complete")
        #expect(try read(line("task_started", at: 5) + text + "\n").isWorking == !isCut, "a kind that is cut off is taken as far as it goes")
    }

    @Test func readsOnFromWhereItWasAlsoInTheMiddleOfALine() throws {
        var rollout = Rollout(file)
        rollout.readOn()
        let text = line("task_started", at: 5, #","text":"\#(String(repeating: "y", count: 600_000))""#), cut = text.index(text.startIndex, offsetBy: 70)
        try home.append(String(text[..<cut]), to: file)
        rollout.readOn()
        #expect(!rollout.isWorking)
        try home.append(String(text[cut...].dropLast()), to: file)
        rollout.readOn()
        #expect(!rollout.isWorking, "the line is not finished")
        try home.append("\n", to: file)
        rollout.readOn()
        #expect(rollout.isWorking)
        try home.append(line("turn_aborted", at: 8), to: file)
        rollout.readOn()
        #expect(!rollout.isWorking)
    }

    @Test func aFileWrittenAnewIsReadAnew() throws {
        var rollout = try read(line("task_started", at: 5))
        #expect(rollout.isWorking)
        try home.write("sessions/2026/12/28/rollout-a.jsonl", head())
        rollout.readOn()
        #expect(!rollout.isWorking)
    }

    @Test(arguments: [("\"cli\"", true), ("\"vscode\"", true), ("\"exec\"", false), (#"{"subagent":{"other":"x"}}"#, false), ("null", false)])
    func whoStartedIt(source: String, isForTheUser: Bool) throws {
        let other = try home.write("rollout-b.jsonl", head(source: source))
        var rollout = Rollout(other)
        rollout.readOn()
        #expect(rollout.head?.isForTheUser == isForTheUser)
    }

    @Test(arguments: [
        (#"{"subagent":{"other":"guardian"}}"#, true), (#"{"subagent":{"other":"Guardian"}}"#, false), (#"{"subagent":{"other":"x"}}"#, false), (#"{"subagent":"review"}"#, false),
        (#"{"other":"guardian"}"#, false), ("\"guardian\"", false), ("\"cli\"", false), ("null", false),
    ])
    func whetherItIsTheReviewersOwn(source: String, isReviewer: Bool) throws {
        var rollout = Rollout(try home.write("rollout-b.jsonl", head(source: source)))
        rollout.readOn()
        #expect(rollout.head?.isReviewer == isReviewer)
    }

    @Test(arguments: ["", "junk\n", #"{"type":"session_meta"}"# + "\n", #"{"type":"other","payload":{"id":"a","cwd":"/"}}"# + "\n", "{\"type\":\"session_meta\""])
    func anotherFormatHasNoHead(text: String) throws {
        var rollout = Rollout(try home.write("rollout-c.jsonl", text))
        rollout.readOn()
        #expect(rollout.head == nil && rollout.isJustBegun == !text.contains("\n"))
        var gone = Rollout(home.url.appending(path: "none"))
        gone.readOn()
        #expect(gone.head == nil && !gone.isJustBegun)
    }

    @Test func aFirstLineWithoutAnEndIsAnotherFormat() throws {
        var rollout = Rollout(try home.write("rollout-d.jsonl", String(repeating: "x", count: 1_048_576)))
        rollout.readOn()
        #expect(rollout.head == nil && !rollout.isJustBegun)
    }

    @Test func withoutATimeItIsAsOldAsCanBe() throws {
        var rollout = Rollout(try home.write("rollout-e.jsonl", #"{"type":"session_meta","payload":{"id":"a","cwd":"/"}}"# + "\n"))
        rollout.readOn()
        #expect(rollout.head != nil && rollout.since == .distantPast)
    }

    /// Read at once a file takes at least its own size, until the queue has a rest.
    @Test func aLongSessionIsReadInPieces() throws {
        let part = Data(repeating: 0x61, count: 1_048_576), handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        for _ in 0..<96 { try handle.write(contentsOf: part) }
        try handle.close()
        let before = footprint()
        var rollout = Rollout(file)
        rollout.readOn()
        #expect(footprint() - before < 48 * 1_048_576)
        #expect(rollout.head != nil)
    }
}

struct CodexLookTests {
    private let home: ScratchHome
    private let programs = FakePrograms()
    init() throws { home = try ScratchHome() }

    private func rollout(_ name: String, _ text: String) throws -> URL { try home.write(".codex/sessions/2026/12/28/rollout-\(name).jsonl", text) }
    private func look() -> Look {
        var look = CodexLook(programs: programs)
        return look.look()
    }

    private func terminal(_ id: Int32, started: Date = day) -> RunningProgram { RunningProgram(id: id, hasTerminal: true, started: started) }
    private let service = RunningProgram(id: 50, hasTerminal: false, isOnItsOwn: true, started: day)

    @Test func withoutCodexThereIsNothing() throws {
        _ = try rollout("old", head() + line("task_started", at: 5))
        #expect(look().report == .nothing && look().processes.isEmpty)
        programs.start("codex", terminal(7))
        #expect(look().report == .nothing && look().processes == [7])
    }

    @Test func aSessionIsKnownByTheFileItsProcessHolds() throws {
        let file = try rollout("a", head() + line("task_started", at: 5)), other = try home.write(".codex/sessions/notes.jsonl", head("s2"))
        try home.write(".codex/session_index.jsonl", #"{"id":"s1","thread_name":"First"}"# + "\njunk\n" + #"{"id":"s1","thread_name":" Fix\u202Etxt "}"# + "\n")
        programs.start("codex", terminal(7), holding: [file, other, home.url])
        let session = try #require(look().report.sessions.first)
        #expect(look().report.sessions.count == 1)
        #expect(session.id == SessionID(source: .codex, value: "s1") && session.name == "Fix⟨U+202E⟩txt" && session.folder.path == "/work/shop")
        #expect(session.activity == .working && session.processID == 7 && !session.isBackground && session.link == nil)
    }

    @Test func withoutATitleItHasTheNameOfItsFolderAndALaterTitleIsTaken() throws {
        let file = try rollout("a", head())
        programs.start("codex", terminal(7), holding: [file])
        var watching = CodexLook(programs: programs)
        #expect(watching.look().report.sessions.first?.name == "shop")
        try home.write(".codex/session_index.jsonl", #"{"id":"s1","thread_name":"Later"}"#)
        #expect(watching.look().report.sessions.first?.name == "Later")
        let index = home.url.appending(path: ".codex/session_index.jsonl")
        try home.write(".codex/session_index.jsonl", #"{"id":"s1","thread_name":"Last"}"#)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: 5)], ofItemAtPath: index.path)
        #expect(watching.look().report.sessions.first?.name == "Last")
    }

    @Test func aTurnThatWasCutOffWithItsProcessIsOver() throws {
        let file = try rollout("a", head() + line("task_started", at: 5))
        programs.start("codex", terminal(7, started: day + 60), holding: [file])
        #expect(look().report.sessions.first?.activity == .idle)
    }

    @Test func whatTheServiceKeepsAfterTheLastTerminalIsLeftOut() throws {
        let resting = try rollout("a", head("rests")), working = try rollout("b", head("works") + line("task_started", at: 5))
        programs.start("codex", service, holding: [resting, working])
        #expect(look().report.sessions.map(\.id.value) == ["works"])
        #expect(look().report.sessions.first?.processID == 50)
        programs.start("codex", terminal(7))
        #expect(look().report.sessions.map(\.id.value) == ["rests", "works"])
        #expect(look().report.sessions.map(\.processID) == [7, 7], "the only terminal there is")
        programs.start("codex", terminal(8))
        #expect(look().report.sessions.map(\.processID) == [50, 50], "nobody can tell which")
        #expect(look().processes == [7, 8, 50])
    }

    @Test func aServiceInsideAnEditorKeepsItsRestingSessions() throws {
        programs.start("codex", RunningProgram(id: 9, hasTerminal: false, started: day), holding: [try rollout("a", head(source: "\"vscode\""))])
        #expect(look().report.sessions.first?.processID == 9)
    }

    @Test func oneSessionInTwoFilesIsOneSession() throws {
        let old = try rollout("a", head() + line("task_started", at: 5)), new = try rollout("b", head() + line("task_complete", at: 9))
        programs.start("codex", terminal(7), holding: [old, new])
        #expect(look().report.sessions.map(\.activity) == [.idle])
    }

    /// "Approve for me": Codex holds a session of its own beside the one it reviews. Another one begun by a session stays in the background.
    @Test func theReviewersOwnSessionIsNone() throws {
        let review = try rollout("g", head("g", source: #"{"subagent":{"other":"guardian"}}"#) + line("task_started", at: 5))
        let helper = try rollout("h", head("h", source: #"{"subagent":{"other":"x"}}"#))
        programs.start("codex", terminal(7), holding: [review])
        #expect(look().report == .nothing, "and no failure")
        programs.start("codex", terminal(8), holding: [try rollout("a", head()), helper, review])
        #expect(look().report.sessions.map(\.id.value) == ["h", "s1"] && look().report.sessions.map(\.isBackground) == [true, false])
    }

    @Test func anUnknownFormatIsAFailureOnlyWhenNothingCanBeRead() throws {
        let junk = try rollout("a", "junk\n")
        programs.start("codex", terminal(7), holding: [junk])
        #expect(look().report == .failing(.unreadable))
        programs.start("codex", terminal(6), holding: [try rollout("0", "")])
        #expect(look().report == .failing(.unreadable))
        programs.start("codex", terminal(8), holding: [try rollout("b", head())])
        #expect(look().report.sessions.count == 1)
    }

    @Test func aSessionJustBegunIsNoFailure() throws {
        let file = try rollout("a", "")
        programs.start("codex", terminal(7), holding: [file])
        var watching = CodexLook(programs: programs)
        let first = watching.look()
        #expect(first.report == .nothing && first.files == [file], "its next write is waited for")
        try home.append(head(), to: file)
        #expect(watching.look().report.sessions.count == 1)
    }

    @Test func theSourceTellsWhenASessionBeginsWorksAndEnds() async throws {
        let link = home.url.appending(path: "link-to-home")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: home.url)
        let source = CodexSessionSource(home: link, programs: programs), last = Last() // the folder is made later
        #expect(source.source == .codex)
        let task = Task { for await report in source.reports() { await last.set(report) } }
        defer { task.cancel() }
        #expect(await eventually { await last.report == .nothing })
        let file = try rollout("a", head())
        programs.start("codex", terminal(7), holding: [file])
        try home.append(line("task_started", at: 5), to: file)
        #expect(await eventually { await last.report?.sessions.first?.activity == .working })
        let open = try FileHandle(forWritingTo: file) // as Codex has it, all the time
        try open.seekToEnd()
        for second in [9, 20, 40] {
            try await Task.sleep(for: .milliseconds(600))
            let isOver = second != 20
            try open.write(contentsOf: Data(line(isOver ? "task_complete" : "task_started", at: second).utf8))
            #expect(await eventually { await last.report?.sessions.first?.activity == (isOver ? .idle : .working) })
        }
        try open.close()
        programs.end(7)
        try home.append(line("token_count", at: 10), to: file)
        #expect(await eventually { await last.report == .nothing })
    }
}

/// The memory this process has to itself.
private func footprint() -> Int {
    var usage = rusage_info_v4()
    let result = withUnsafeMutablePointer(to: &usage) { pointer in
        pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0) }
    }
    return result == 0 ? Int(usage.ri_phys_footprint) : 0
}

private actor Last {
    private(set) var report: SourceReport?
    func set(_ report: SourceReport) { self.report = report }
}
