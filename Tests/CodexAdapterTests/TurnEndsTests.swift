@testable import CodexAdapter
import Core
import Foundation
import SystemWatch
import Testing
import TestSupport

private let day = Date(timeIntervalSince1970: 1_798_448_400) // 2026-12-28 09:00:00 UTC
private let head = #"{"timestamp":"2026-12-28T09:00:00.000Z","ordinal":0,"type":"session_meta","payload":{"id":"s1","cwd":"/work/shop","source":"cli"}}"# + "\n"

private func event(_ kind: String, at second: Int, _ more: String = "") -> String {
    #"{"timestamp":"2026-12-28T09:00:\#(String(format: "%02d", second)).000Z","ordinal":1,"type":"event_msg","payload":{"type":"\#(kind)"\#(more)}}"# + "\n"
}

/// As Codex 0.180 was seen to write it on 2027-01-02. `cause` is what stands for the kind of the error, `nil` for a turn that came to its end.
private func over(_ cause: String?, at second: Int = 20, said: String = "null", error words: String = "exceeded retry limit") -> String {
    let error = cause.map { #","error":{"message":"\#(words)","codex_error_info":\#($0)}"# } ?? ""
    return event("task_complete", at: second, #","root_turn_id":"t","turn_id":"t","last_agent_message":\#(said)\#(error),"started_at":1798913997,"completed_at":1798913997,"duration_ms":123,"time_to_first_token_ms":21"#)
}

private let tooMany = #"{"response_too_many_failed_attempts":{"http_status_code":429}}"#

struct TurnEndingTests {
    private let home: ScratchHome
    init() throws { home = try ScratchHome() }

    private func ending(_ text: String) throws -> TurnEnding? {
        var rollout = Rollout(try home.write("rollout-a.jsonl", head + text))
        rollout.readOn()
        return rollout.ending
    }

    @Test(arguments: [
        (tooMany, .tooManyRequests), (#""usage_limit_exceeded""#, .tooManyRequests), (#""rate_limit_exceeded""#, .tooManyRequests), (#"{"http_connection_failed":{"http_status_code":429,"more":1}}"#, .tooManyRequests),
        (#""unauthorized""#, .signIn), (#"{"http_connection_failed":{"http_status_code":401}}"#, .signIn), (#"{"http_connection_failed":{"http_status_code":402}}"#, .billing),
        (#""internal_server_error""#, .other), (#"{"http_connection_failed":{"http_status_code":500}}"#, .other), (#"{"response_stream_disconnected":{"http_status_code":null}}"#, .other),
        (#"{"active_turn_not_steerable":{"turn_kind":"review"}}"#, .other), (#""a_new_one""#, .other), ("null", .other), ("", .other), ("{}", .other), ("7", .other),
    ] as [(String, StopCause)])
    func anErrorHasItsCause(cause: String, expected: StopCause) throws {
        #expect(try ending(over(cause))?.stop() == expected)
    }

    @Test func aTurnThatCameToItsEndHasNone() throws {
        let good = try #require(try ending(over(nil)))
        #expect(good.stop() == nil)
        #expect(try ending(event("turn_complete", at: 20))?.stop() == nil && ending("") == nil)
    }

    @Test func theUserBreaksOffATurnAndTheNextOneHasNoEndYet() throws {
        #expect(try ending(over(tooMany) + event("turn_aborted", at: 30)) == nil)
        #expect(try ending(over(tooMany) + event("task_started", at: 30)) == nil)
        #expect(try ending(over(tooMany) + event("token_count", at: 30))?.stop() == .tooManyRequests)
        #expect(try ending(over(tooMany) + event("task_started", at: 30) + over(nil, at: 40))?.stop() == nil)
    }

    /// Whatever the agent or the service has said, and wherever in it the part begins that is read.
    @Test func whatWasSaidIsNoError() throws {
        let said = #","codex_error_info":"usage_limit_exceeded","http_status_code":429}"#.replacing("\"", with: "\\\"")
        for size in 180..<420 { #expect(try ending(over(nil, said: "\"\(said)\(String(repeating: "x", count: size))\""))?.stop() == nil) }
        #expect(try ending(over(#""unauthorized""#, said: "\"\(said)\"", error: said))?.stop() == .signIn)
    }

    @Test func aLongMessageStandsInNoWay() throws {
        let long = String(repeating: "y", count: 700_000)
        let end = try #require(try ending(over(nil, at: 10) + over(tooMany, said: "\"\(long)\"", error: long)))
        #expect(end.stop() == .tooManyRequests && end.line.upperBound - end.line.lowerBound > 1_400_000)
    }

    @Test func whatStandsBehindTheErrorIsNotPartOfIt() throws {
        #expect(try ending(event("task_complete", at: 20, #","error":{"message":"m","codex_error_info":null},"after":{"http_status_code":429,"unauthorized":"unauthorized"}"#))?.stop() == .other)
    }

    /// Codex writes an error also where it goes on.
    @Test func theLineBeforeIsOfAnotherKind() throws {
        #expect(try ending(event("error", at: 19, #","message":"m","codex_error_info":"usage_limit_exceeded""#) + event("task_complete", at: 20))?.stop() == nil)
    }

    @Test func aFileThatIsGoneTellsNothing() throws {
        let end = try #require(try ending(over(tooMany)))
        try home.write("rollout-a.jsonl", head)
        #expect(end.stop() == nil, "shorter than it was")
        try FileManager.default.removeItem(at: end.file)
        #expect(end.stop() == nil)
    }

    /// Where a line stands is known however it has come: in parts, after others, in a file written anew.
    @Test func itsPlaceIsKnown() throws {
        let file = try home.write("rollout-b.jsonl", head), text = over(tooMany), cut = text.index(text.startIndex, offsetBy: 300)
        var rollout = Rollout(file)
        rollout.readOn()
        for part in [event("token_count", at: 3) + String(text[..<cut]), String(text[cut...].dropLast())] {
            try home.append(part, to: file)
            rollout.readOn()
            #expect(rollout.ending == nil)
        }
        try home.append("\n", to: file)
        rollout.readOn()
        #expect(rollout.ending?.stop() == .tooManyRequests)
        let all = try Data(contentsOf: file), line = try #require(rollout.ending?.line)
        #expect(String(decoding: all[Int(line.lowerBound)..<Int(line.upperBound)], as: UTF8.self) + "\n" == text)
        try home.write("rollout-b.jsonl", head)
        rollout.readOn()
        #expect(rollout.ending == nil)
        try home.append(over(#""unauthorized""#), to: file)
        rollout.readOn()
        #expect(rollout.ending?.stop() == .signIn)
    }
}

/// What is told of turns that an error has ended, by looks at the rollouts.
struct StoppedTurnTests {
    private final class Told { var stops: [TurnStop] = [] }

    private let home: ScratchHome, file: URL
    private let programs = FakePrograms(), asks = CodexAsks(), told = Told()
    private var watching: CodexLook

    init() throws {
        home = try ScratchHome()
        file = try home.write(".codex/sessions/rollout-a.jsonl", head)
        programs.start("codex", RunningProgram(id: 7, hasTerminal: true, started: day), holding: [file])
        watching = CodexLook(programs: programs, asks: asks, stopped: { [told] in told.stops.append($0) })
    }

    @discardableResult private mutating func see(_ text: String = "") throws -> Session? {
        try home.append(text, to: file)
        return watching.look().report.sessions.first
    }

    private func stop(at second: Double, _ cause: StopCause) -> TurnStop { TurnStop(session: SessionID(source: .codex, value: "s1"), moment: day + second, cause: cause) }

    @Test mutating func aTurnThatAnErrorEndsIsToldOnce() throws {
        #expect(try see(event("task_started", at: 5))?.activity == .working && told.stops.isEmpty)
        #expect(try see(over(tooMany))?.since == day + 20)
        #expect(told.stops == [stop(at: 20, .tooManyRequests)], "at the time that the list has")
        _ = try see(event("token_count", at: 21))
        #expect(told.stops.count == 1)
        _ = try see(event("task_started", at: 30))
        _ = try see(over(#""unauthorized""#, at: 40))
        #expect(told.stops == [stop(at: 20, .tooManyRequests), stop(at: 40, .signIn)])
    }

    @Test mutating func oneThatIsStoppedWhereItWaitedIsToldToo() throws {
        asks.hear(.arrived(IncomingRequest(
            id: RequestID(UUID()), request: PermissionRequest(source: .codex, sessionID: "s1", folder: "~", tool: "Bash", parts: []), arrived: day + 10, reply: FakeReply()
        )))
        #expect(try see(event("task_started", at: 5))?.activity == .waiting)
        _ = try see(over(tooMany))
        #expect(told.stops.count == 1)
    }

    @Test mutating func othersAreNotTold() throws {
        for end in [over(nil), event("turn_aborted", at: 20)] {
            _ = try see(event("task_started", at: 5))
            #expect(try see(end)?.activity == .idle && told.stops.isEmpty)
        }
    }

    /// One from before is in the marks of the app.
    @Test mutating func oneThatBeginsAndEndsBetweenTwoLooksIsToldOnce() throws {
        try see(event("task_started", at: 1) + over(nil, at: 2))
        try see(event("task_started", at: 5) + over(tooMany, at: 6))
        #expect(told.stops.map(\.cause) == [.tooManyRequests])
        try see()
        #expect(told.stops.count == 1)
        try see(event("task_started", at: 8) + over(nil, at: 9))
        #expect(told.stops.count == 1)
    }

    @Test mutating func oneThatWasOverBeforeAnybodyLookedIsNotTold() throws {
        #expect(try see(event("task_started", at: 5) + over(tooMany))?.activity == .idle)
        _ = try see()
        #expect(told.stops.isEmpty)
    }

    /// Its process has been started anew between two looks.
    @Test mutating func aTurnThatWasCutOffIsNotTold() throws {
        _ = try see(event("task_started", at: 5))
        programs.end(7)
        programs.start("codex", RunningProgram(id: 8, hasTerminal: true, started: day + 60), holding: [file])
        #expect(try see()?.activity == .idle && told.stops.isEmpty)
    }

    /// How the turn before ended says nothing of the one that goes on.
    @Test func whileATurnGoesOnNobodyAsksHowItEnded() {
        let id = SessionID(source: .codex, value: "s1"), told = Told()
        var ends = TurnEnds { told.stops.append($0) }
        for activity in [Session.Activity.working, .working, .waiting] {
            ends.follow([Session(id: id, name: "", folder: home.url, activity: activity, since: day, processID: 7)]) { _ in Issue.record("too early"); return nil }
        }
        var asked: [SessionID] = []
        for _ in 0..<2 { ends.follow([Session(id: id, name: "", folder: home.url, activity: .idle, since: day, processID: 7)]) { asked.append($0); return nil } }
        #expect(asked == [id] && told.stops.isEmpty)
    }

    @Test mutating func ofTwoFilesOfASessionTheLaterTells() throws {
        let old = try home.write(".codex/sessions/rollout-0.jsonl", head + event("task_started", at: 1) + over(#""unauthorized""#, at: 2))
        programs.start("codex", RunningProgram(id: 9, hasTerminal: true, started: day), holding: [old])
        _ = try see(event("task_started", at: 5))
        _ = try see(over(tooMany))
        #expect(told.stops.map(\.cause) == [.tooManyRequests])
    }

    @Test(.timeLimit(.minutes(1))) func theSourceTellsIt() async throws {
        let (stops, hand) = AsyncStream<TurnStop>.makeStream()
        let source = CodexSessionSource(home: home.url, programs: programs) { hand.yield($0) }
        try home.append(event("task_started", at: 5), to: file)
        var reports = source.reports().makeAsyncIterator(), heard = stops.makeAsyncIterator()
        #expect(await reports.next()?.sessions.first?.activity == .working)
        try home.append(over(#""unauthorized""#), to: file)
        #expect(await heard.next()?.cause == .signIn)
        #expect(await reports.next()?.sessions.first?.activity == .idle)
    }
}
