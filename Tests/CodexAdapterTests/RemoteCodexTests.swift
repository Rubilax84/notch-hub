@testable import CodexAdapter
import Core
import Foundation
import RemoteHosts
import Testing
import TestSupport

private let server = AgentSource(name: "Codex", computer: "dev-vm")

private func json(_ id: String = "s", cwd: String = "/home/dev/shop", source: String? = "cli", since: String? = "2026-12-28T09:00:07.000Z", title: String? = nil) -> String {
    let more = [("source", source), ("since", since), ("title", title)].map { name, value in value.map { #","\#(name)":"\#($0)""# } ?? "" }
    return #"{"id":"\#(id)","cwd":"\#(cwd)"\#(more.joined())}"#
}

private let nine = 1_798_448_400.0 // 2026-12-28 09:00:00 UTC

private func terminal(_ id: Int32, started: Double? = nine) -> RemoteProcess {
    RemoteProcess(id: id, hasTerminal: true, isOnItsOwn: false, started: started.map(Date.init(timeIntervalSince1970:)))
}

private func held(_ text: String, by holder: Int32 = 7, isWorking: Bool = true) -> HeldSession { HeldSession(holder: holder, isWorking: isWorking, contents: Data(text.utf8)) }

struct RemoteRolloutReaderTests {
    private func read(_ sessions: [HeldSession], among processes: [RemoteProcess] = [terminal(7)]) -> SourceReport {
        var reader = RemoteRolloutReader(source: server)
        return reader.read(HeldSessionList(processes, sessions))
    }

    @Test func readsThemAsSessionsOfThatComputer() throws {
        let session = try #require(read([held(json(title: #" Fix\u202Etxt "#))]).sessions.first)
        #expect(session.id == SessionID(source: server, value: "s") && session.id != SessionID(source: .codex, value: "s"))
        #expect(session.name == "Fix⟨U+202E⟩txt" && session.activity == .working && session.since == Date(timeIntervalSince1970: nine + 7) && session.processID == 7)
        #expect(session.folder.path(percentEncoded: false) == "/home/dev/shop/" && !session.isBackground && session.link == nil)
        #expect(read([held(json(), isWorking: false)]).sessions.map(\.activity) == [.idle])
        #expect(read([held(json())]).sessions.map(\.name) == ["shop"], "without a title it has the name of its folder")
    }

    @Test(arguments: [("cli", false), ("vscode", false), ("exec", true), (nil, true)] as [(String?, Bool)])
    func whatNobodyTalksToIsInTheBackground(source: String?, isBackground: Bool) {
        #expect(read([held(json(source: source))]).sessions.map(\.isBackground) == [isBackground])
    }

    /// The rules of this Mac, by the clock there.
    @Test func aTurnFromBeforeItsProcessIsOver() {
        #expect(read([held(json())], among: [terminal(7, started: nine + 8)]).sessions.map(\.activity) == [.idle])
        #expect(read([held(json())], among: [terminal(7, started: nine + 7)]).sessions.map(\.activity) == [.working])
        #expect(read([held(json())], among: [terminal(7, started: nil)]).sessions.map(\.activity) == [.working], "nobody knows that it is from before")
    }

    @Test func whatTheServiceKeepsAfterTheLastTerminalIsLeftOut() {
        let service = RemoteProcess(id: 50, hasTerminal: false, isOnItsOwn: true, started: nil), sessions = [held(json(), by: 50, isWorking: false)]
        #expect(read(sessions, among: [service]) == .nothing)
        #expect(read(sessions, among: [service, terminal(7)]).sessions.map(\.processID) == [7])
        #expect(read(sessions, among: [service, terminal(7), terminal(8)]).sessions.map(\.processID) == [50])
    }

    @Test(arguments: [
        "", "{}", "junk", json(String(repeating: "a", count: 4097)), json(cwd: "/" + String(repeating: "a", count: 4096)), json(title: String(repeating: "a", count: 4097)),
        #"{"id":"s","cwd":"/w","x":\#(String(repeating: "[", count: 5000))\#(String(repeating: "]", count: 5000))}"#, #"{"id":7,"cwd":"/w"}"#,
        #"{"id":"s","cwd":"/w","x":\#(String(repeating: "[", count: 40))\#(String(repeating: "]", count: 40))}"#,
    ])
    func whatIsBeyondReasonIsNotRead(text: String) async {
        let report = await Task.detached { [self] in read([held(text)]) }.value // on the small stack of a shared thread
        #expect(report == .failing(.unreadable))
        #expect(read([held(text), held(json("t"))]).sessions.map(\.id.value) == ["t"], "the rest are shown")
    }

    @Test func aSessionThatNobodyHoldsIsNone() { #expect(read([held(json(), by: 9)]) == .nothing) }

    /// The server's clock is not ours, and no two messages take the same time.
    @Test func speaksByTheClockOfThisMac() {
        var reader = RemoteRolloutReader(source: server)
        func since(_ time: String?, lag: Double, started: Double = nine) -> Double? {
            reader.read(HeldSessionList([terminal(7, started: started)], [held(json(since: time))], lag: lag)).sessions.first?.since.timeIntervalSince1970
        }
        #expect(since("2026-12-28T09:00:07.000Z", lag: 100.5) == nine + 107.5)
        #expect(since("2026-12-28T09:00:07.000Z", lag: 101) == nine + 107.5, "nothing has changed there")
        #expect(since("2026-12-28T09:00:08.000Z", lag: 101) == nine + 109)
        #expect(since("2026-12-28T09:00:09.000Z", lag: -1e30) == 0 && since("2026-12-28T09:00:10.000Z", lag: 1e30) == 1e11)
        #expect(since("yesterday", lag: 5) == 0 && since(nil, lag: 5) == 0)
        // However far apart the clocks are: whether a turn is from before is asked by the one there.
        #expect(reader.read(HeldSessionList([terminal(7)], [held(json("t"))], lag: -5000)).sessions.map(\.activity) == [.working])
    }
}

@Suite(.timeLimit(.minutes(1)))
struct RemoteCodexSessionsTests {
    @Test func aConnectionThatEndsTakesItsSessionsWithIt() async {
        let sessions = RemoteCodexSessions(of: server)
        #expect(sessions.source == server)
        var reports = sessions.reports().makeAsyncIterator()
        for id in ["a", "b"] { // one connection after the other
            let (lists, tell) = AsyncStream.makeStream(of: HeldSessionList.self)
            let following = Task { await sessions.follow(lists) }
            tell.yield(HeldSessionList([terminal(7)], [held(json(id))]))
            #expect(await reports.next()?.sessions.map(\.id.value) == [id])
            tell.finish()
            await following.value
            #expect(await reports.next() == .nothing)
        }
    }
}
