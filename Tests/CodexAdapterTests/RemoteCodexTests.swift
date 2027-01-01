@testable import CodexAdapter
import Core
import Foundation
import RemoteHosts
import Synchronization
import Testing
import TestSupport

private let server = AgentSource(name: "Codex", computer: "dev-vm")

private func json(_ id: String = "s", cwd: String = "/home/dev/shop", source: String? = "cli", since: String? = "2026-12-28T09:00:07.000Z", title: String? = nil, result: String? = nil, command: Double? = nil) -> String {
    let more = [("source", source), ("since", since), ("title", title), ("result", result)].map { name, value in value.map { #","\#(name)":"\#($0)""# } ?? "" }
    let last = command.map { #","command":\#(UInt64($0 * 1000))"# } ?? ""
    return #"{"id":"\#(id)","cwd":"\#(cwd)"\#(more.joined())\#(last)}"#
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
        #expect(since("2026-12-28T09:00:09.000Z", lag: -1e30) == 0 && since("2026-12-28T09:00:10.000Z", lag: 1e30) == 0)
        #expect(since("yesterday", lag: 5) == 0 && since(nil, lag: 5) == 0)
        // However far apart the clocks are: whether a turn is from before is asked by the one there.
        #expect(reader.read(HeldSessionList([terminal(7)], [held(json("t"))], lag: -5000)).sessions.map(\.activity) == [.working])
    }
}

private struct NoReply: ReplyChannel {
    func send(_ answer: Answer) async -> Delivery { .gone }
    func release() {}
}

private func asking(_ second: Double, _ id: RequestID = RequestID(UUID())) -> RequestEvent {
    .arrived(IncomingRequest(
        id: id, request: PermissionRequest(source: server, sessionID: "s", agentID: nil, folder: "~", tool: "Bash", parts: []),
        arrived: Date(timeIntervalSince1970: nine + second), reply: NoReply()
    ))
}

/// The clock there is 100 s behind: what stands at 7 s in the file was at 107 s here.
struct RemoteWaitingTests {
    private let asks = CodexAsks()

    private func activity(_ text: String, isWorking: Bool = true) -> Session.Activity? {
        var reader = RemoteRolloutReader(source: server, asks: asks)
        return reader.read(HeldSessionList([terminal(7)], [held(text, isWorking: isWorking)], lag: 100)).sessions.first?.activity
    }

    @Test func waitsByTheClockOfThisMac() {
        asks.hear(asking(110))
        var reader = RemoteRolloutReader(source: server, asks: asks)
        let session = reader.read(HeldSessionList([terminal(7)], [held(json(result: "2026-12-28T09:00:09.000Z", command: nine + 8))], lag: 100)).sessions.first
        #expect(session?.activity == .waiting && session?.since == Date(timeIntervalSince1970: nine + 110))
    }

    @Test(arguments: [json(result: "2026-12-28T09:00:11.000Z", command: 0), json(command: nine + 11), json(since: "2026-12-28T09:00:11.000Z", command: 0)])
    func whatFollowsAnAnswerEndsIt(text: String) {
        asks.hear(asking(110))
        #expect(activity(text) == .working && activity(json(command: 0)) == .working, "and it stays so")
    }

    /// What stands at 9 s was there before the question. A list that was 3 s longer on its way than another makes it look like an answer.
    @Test func aListThatWasLongOnItsWayEndsNothing() {
        var reader = RemoteRolloutReader(source: server, asks: asks)
        func activity(_ second: String, lag: Double) -> Session.Activity? {
            reader.read(HeldSessionList([terminal(7)], [held(json(result: "2026-12-28T09:00:\(second).000Z", command: 0))], lag: lag)).sessions.first?.activity
        }
        #expect(activity("09", lag: 104) == .working, "nobody has asked")
        asks.hear(asking(110))
        #expect(["09", "09", "09"].enumerated().map { activity($1, lag: [100, 103, 100][$0]) } == [.waiting, .working, .waiting])
        #expect(activity("11", lag: 103) == .working && activity("09", lag: 100) == .working, "that was an answer, however long it took")
    }

    /// From then on all there seems older than it is. What was written before seems newer: of a turn that began then nobody can say that it waits.
    @Test func whenTheClockThereIsSetBackNothingWaitsThatWasAnswered() {
        asks.hear(asking(110))
        var reader = RemoteRolloutReader(source: server, asks: asks)
        func activity(_ text: String, lag: Double) -> Session.Activity? { reader.read(HeldSessionList([terminal(7, started: nil)], [held(text)], lag: lag)).sessions.first?.activity }
        #expect(activity(json(command: 0), lag: 100) == .waiting)
        let answered = json(since: "2026-12-28T08:00:11.000Z", result: "2026-12-28T08:00:11.000Z", command: 0)
        #expect(activity(json(command: nine - 3589), lag: 3700) == .working && activity(answered, lag: 3700) == .working && activity(answered, lag: 3701) == .working)
        asks.hear(asking(150))
        #expect(activity(answered, lag: 3700) == .waiting, "and a question of the next turn is known")
    }

    @Test func whenTheClockThereIsSetForwardAnAnswerIsSeen() {
        asks.hear(asking(110))
        var reader = RemoteRolloutReader(source: server, asks: asks)
        func activity(_ result: String, lag: Double) -> Session.Activity? { reader.read(HeldSessionList([terminal(7)], [held(json(result: result, command: 0))], lag: lag)).sessions.first?.activity }
        #expect(activity("2026-12-28T09:00:09.000Z", lag: 100) == .waiting && activity("2026-12-28T09:00:09.000Z", lag: -3500) == .waiting)
        #expect(activity("2026-12-28T10:00:11.000Z", lag: -3500) == .working)
    }

    /// Linux tells only the second in which it was started.
    @Test func aCommandMayBeToldASecondEarly() {
        asks.hear(asking(110))
        #expect(activity(json(command: nine + 8.9)) == .waiting)
        #expect(activity(json(command: nine + 9.1)) == .working)
    }

    /// Its clock was never set: 0 is no command, and not one that has just begun.
    @Test func withoutACommandNoneHasBegun() {
        asks.hear(asking(110))
        var reader = RemoteRolloutReader(source: server, asks: asks)
        let sessions = reader.read(HeldSessionList([terminal(7, started: 0)], [held(json(since: "1970-01-01T00:00:05.000Z", command: 0))], lag: nine + 104)).sessions
        #expect(sessions.map(\.activity) == [.waiting])
        asks.hear(asking(104.5))
        #expect(reader.read(HeldSessionList([terminal(7, started: 0)], [held(json(since: "1970-01-01T00:00:00.000Z", command: 0))], lag: nine + 104)).sessions.map(\.activity) == [.waiting])
    }

    /// The list may be from before the turn began: that is no answer.
    @Test func aListFromBeforeDoesNotEndIt() {
        asks.hear(asking(110))
        #expect(activity(json(command: 0), isWorking: false) == .idle)
        #expect(activity(json(command: 0)) == .waiting)
    }

    @Test func anEarlierHelperSeesNoAnswers() {
        let id = RequestID(UUID())
        asks.hear(asking(110, id))
        #expect(activity(json()) == .waiting, "the hook is still there")
        asks.hear(.closed(id))
        #expect(activity(json()) == .working)
    }
}

@Suite(.timeLimit(.minutes(1)))
struct RemoteCodexSessionsTests {
    @Test func theListIsToldAgainWhenOneAsks() async {
        let asks = CodexAsks(), sessions = RemoteCodexSessions(of: server, asks: asks), (lists, tell) = AsyncStream.makeStream(of: HeldSessionList.self)
        let following = Task { await sessions.follow(lists) }
        var reports = sessions.reports().makeAsyncIterator()
        tell.yield(HeldSessionList([terminal(7)], [held(json(command: 0))]))
        #expect(await reports.next()?.sessions.map(\.activity) == [.working])
        asks.hear(asking(10))
        #expect(await reports.next()?.sessions.map(\.activity) == [.waiting])
        tell.finish()
        await following.value
    }

    /// A list comes with each command, and mostly all that is shown is as it was.
    @Test func theSameIsToldOnce() {
        var reader = RemoteRolloutReader(source: server)
        func news(_ text: String) -> [String]? { reader.news(HeldSessionList([terminal(7)], [held(text)]))?.sessions.map(\.name) }
        #expect(news(json(title: "a", command: 0)) == ["a"])
        #expect(news(json(title: "a", command: nine + 8)) == nil && news(json(title: "a", command: 0)) == nil)
        #expect(news(json(title: "b", command: 0)) == ["b"] && news(json(title: "a", command: 0)) == ["a"])
    }

    @Test func whatIsNewIsToldAfterWhatIsNot() async {
        let sessions = RemoteCodexSessions(of: server), (lists, tell) = AsyncStream.makeStream(of: HeldSessionList.self)
        let following = Task { await sessions.follow(lists) }
        var reports = sessions.reports().makeAsyncIterator()
        for (titles, expected) in [(["a"], "a"), (["a", "b"], "b")] {
            for title in titles { tell.yield(HeldSessionList([terminal(7)], [held(json(title: title))])) }
            #expect(await reports.next()?.sessions.map(\.name) == [expected])
        }
        tell.finish()
        await following.value
    }

    /// Each is the whole. The end is asked for once the last has been passed on.
    @Test func whoeverComesLateGetsTheLatestListAlone() async {
        let left = Mutex([1, 2, 3]), (ended, tell) = AsyncStream.makeStream(of: Void.self)
        let numbers = AsyncStream<Int>(unfolding: {
            let next = left.withLock { $0.isEmpty ? nil : $0.removeFirst() }
            if next == nil { tell.finish() }
            return next
        })
        let told = numbers.again(at: AsyncStream { $0.finish() })
        for await _ in ended {}
        #expect(await told.reduce(into: []) { $0.append($1) } == [3])
    }

    @Test func aConnectionThatEndsTakesItsSessionsWithIt() async {
        let sessions = RemoteCodexSessions(of: server)
        #expect(sessions.source == server)
        var reports = sessions.reports().makeAsyncIterator()
        for id in ["a", "b", "b"] { // one connection after the other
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
