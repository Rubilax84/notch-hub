import Core
import Foundation
import SQLite3
import SystemWatch
import Testing
import TestSupport
@testable import AntigravityAdapter

/// A conversation's own file as version 1.6.7 makes it, and a hand that writes into it.
private final class FakeConversation {
    let file: URL
    private var database: OpaquePointer?
    private var turns = 0, steps = 0

    init(_ id: String, in home: ScratchHome) throws {
        file = try home.write(".gemini/antigravity-cli/conversations/\(id).db")
        sqlite3_open(file.path, &database)
        run("PRAGMA journal_mode = WAL")
        run("CREATE TABLE executor_metadata (idx integer, data blob, PRIMARY KEY (idx))")
        run("CREATE TABLE steps (idx integer, step_type integer NOT NULL DEFAULT 0, status integer NOT NULL DEFAULT 0, step_payload blob, PRIMARY KEY (idx))")
    }

    deinit { sqlite3_close(database) }

    func run(_ words: String) { #expect(sqlite3_exec(database, words, nil, nil, nil) == SQLITE_OK) }

    /// 1 by an error, 2 by the user, 4 by itself.
    func end(_ reason: Int) {
        put(wire(1, reason) + wire(2, 300) + wire(10, Data(repeating: 65, count: 9000)), into: "executor_metadata (idx, data) VALUES (\(turns), ?1)")
        turns += 1
    }

    func step(_ type: Int, _ payload: Data = Data()) {
        put(payload, into: "steps (idx, step_type, step_payload) VALUES (\(steps), \(type), ?1)")
        steps += 1
    }

    /// The message of an error, with the number that the service has answered with.
    func error(_ code: Int?, as type: Int = 17) {
        let answer = wire(1, Data("Resets in 3h.".utf8)) + (code.map { wire(7, $0) } ?? Data()) + wire(9, Data("429".utf8))
        step(type, wire(1, type) + wire(4, 3) + wire(24, wire(3, answer) + wire(5, 1)))
    }

    private func put(_ bytes: Data, into place: String) {
        var statement: OpaquePointer?
        #expect(sqlite3_prepare_v2(database, "INSERT INTO " + place, -1, &statement, nil) == SQLITE_OK)
        bytes.withUnsafeBytes { _ = sqlite3_bind_blob(statement, 1, $0.baseAddress, Int32($0.count), unsafeBitCast(-1, to: sqlite3_destructor_type.self)) }
        #expect(sqlite3_step(statement) == SQLITE_DONE)
        sqlite3_finalize(statement)
    }
}

private func varint(_ number: Int) -> Data {
    var rest = number, bytes = Data()
    while rest > 0x7F { bytes.append(UInt8(rest & 0x7F | 0x80)); rest >>= 7 }
    return bytes + [UInt8(rest)]
}
private func wire(_ field: Int, _ number: Int) -> Data { varint(field << 3) + varint(number) }
private func wire(_ field: Int, _ bytes: Data) -> Data { varint(field << 3 | 2) + varint(bytes.count) + bytes }

@Suite(.timeLimit(.minutes(1)))
struct TurnEndingTests {
    private let home: ScratchHome
    private let talk: FakeConversation
    init() throws { home = try ScratchHome(); talk = try FakeConversation("a", in: home) }

    private func stop() throws -> StopCause? { try TurnEnding(file: talk.file).stop() }

    @Test(arguments: [(429, StopCause.tooManyRequests), (402, .billing), (401, .signIn), (403, .other), (400, .other), (503, .other), (nil, .other)] as [(Int?, StopCause)])
    func anErrorHasItsCause(code: Int?, cause: StopCause) throws {
        talk.error(code)
        talk.end(1)
        #expect(try stop() == cause)
    }

    @Test(arguments: [0, 2, 3, 4, 5, 6, 8, 129])
    func anyOtherReasonIsNoError(reason: Int) throws {
        talk.error(429) // of a try that was followed by another
        talk.end(reason)
        #expect(try stop() == nil)
    }

    @Test func onlyTheLastTurnCounts() throws {
        #expect(try stop() == nil, "none has ended yet")
        talk.error(429)
        talk.end(1)
        talk.step(15)
        talk.end(4)
        #expect(try stop() == nil)
        talk.end(1)
        #expect(try stop() == .other, "the last step is no message of an error, and the one before is of another turn")
        talk.error(429, as: 15)
        #expect(try stop() == .other, "only a message of an error has that number there")
    }

    @Test func aMessageThatIsNoneIsOfAnUnknownCause() throws {
        talk.step(17, Data([0xC2, 0x01, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x01]))
        talk.end(1)
        #expect(try stop() == .other)
    }

    @Test func anotherFormatCannotBeRead() throws {
        talk.end(1)
        talk.run("ALTER TABLE executor_metadata RENAME COLUMN data TO bytes")
        #expect(throws: OwnDatabase.Trouble.unreadable) { try stop() }
        #expect(throws: OwnDatabase.Trouble.unreadable) { try TurnEnding(file: home.url.appending(path: "none.db")).stop() }
    }

    @Test func whatIsNoFileIsNotOpened() {
        let pipe = home.url.appending(path: "pipe.db")
        #expect(mkfifo(pipe.path, 0o600) == 0)
        #expect(throws: OwnDatabase.Trouble.unreadable, "opened, it would wait for somebody to write") { try TurnEnding(file: pipe).stop() }
    }
}

struct WireFieldsTests {
    @Test func fieldsAreFoundPastAllKindsOfOthers() {
        let bytes = wire(1, 70_000) + varint(2 << 3 | 1) + Data(repeating: 0xFF, count: 8) + varint(3 << 3 | 5) + Data(repeating: 0xFF, count: 4) + wire(4, Data("x".utf8)) + wire(200, wire(7, 5)) + wire(1, 9)
        let fields = WireFields(bytes)
        #expect(fields.number(1) == 70_000 && fields.message(200)?.number(7) == 5)
        #expect(fields.number(9) == nil && fields.message(9) == nil && fields.number(4) == nil && fields.message(1) == nil && fields.number(2) == nil)
    }

    @Test(arguments: [
        [], [0x08], [0x08, 0x80], [0x0A, 0x05, 1], [0x09, 1, 2], [0x0D, 1], [0x0B, 0x08, 1], [0x0F],
        [UInt8](repeating: 0xFF, count: 40), [0x12] + [UInt8](repeating: 0xFF, count: 9) + [0x01],
    ] as [[UInt8]])
    func whatIsNoMessageHasNone(bytes: [UInt8]) {
        #expect(WireFields(Data(bytes)).number(1) == nil && WireFields(Data(bytes)).message(1) == nil)
    }

    @Test func aBrokenOneIsReadUpToWhereItBreaks() {
        #expect(WireFields(wire(1, 3) + [0x0B]).number(1) == 3)
        #expect(WireFields((Data([1, 2]) + wire(1, 7)).dropFirst(2)).number(1) == 7, "a part of other bytes does not begin at 0")
    }
}

/// What is told of turns that an error has ended, by looks at the list and at the conversations.
@Suite(.timeLimit(.minutes(1)))
struct StoppedTurnTests {
    private final class Told { var stops: [TurnStop] = [] }

    private let home: ScratchHome
    private let list: FakeList
    private let talk: FakeConversation
    private let programs = FakePrograms()
    private let told = Told()
    private let moment = Date(timeIntervalSince1970: 1_798_900_000)
    private var look: AntigravityLook

    init() throws {
        home = try ScratchHome(); list = try FakeList(in: home); talk = try FakeConversation("a", in: home)
        let lock = try home.write(".gemini/antigravity-cli/presence/a.lock")
        programs.start("agy", RunningProgram(id: 7, hasTerminal: true, started: .now), holding: [lock, list.file])
        look = AntigravityLook(programs: programs, now: { [moment] in moment }, stopped: { [told] in told.stops.append($0) })
    }

    @discardableResult private mutating func see(_ status: String, waits: Int = 0) -> Look {
        list.put("a", status: status, waits: waits)
        return look.look()
    }

    private var id: SessionID { SessionID(source: .antigravity, value: "a") }

    @Test mutating func aTurnThatAnErrorEndsIsToldOnce() throws {
        see("RUNNING")
        talk.error(429)
        talk.end(1)
        #expect(told.stops.isEmpty, "not before it is over")
        let ended = see("IDLE")
        #expect(told.stops == [TurnStop(session: id, moment: moment, cause: .tooManyRequests)] && ended.report.sessions.first?.since == moment && !ended.isIncomplete)
        see("IDLE")
        #expect(told.stops.count == 1)
        see("RUNNING")
        talk.error(nil)
        talk.end(1)
        see("IDLE")
        #expect(told.stops.map(\.cause) == [.tooManyRequests, .other])
    }

    @Test mutating func oneThatIsStoppedWhereItWaitedIsToldToo() throws {
        see("RUNNING", waits: 1)
        talk.end(1)
        see("IDLE")
        #expect(told.stops.count == 1)
    }

    @Test(arguments: [2, 4]) mutating func othersAreNotTold(reason: Int) throws {
        see("RUNNING")
        talk.end(reason)
        #expect(see("IDLE").report.sessions.first?.activity == .idle && told.stops.isEmpty)
    }

    @Test mutating func oneThatWasOverBeforeAnybodyLookedIsNotTold() throws {
        talk.end(1)
        see("IDLE")
        see("IDLE")
        #expect(told.stops.isEmpty)
    }

    @Test mutating func aBusyConversationIsAskedAgain() throws {
        see("RUNNING")
        talk.end(1)
        talk.run("PRAGMA journal_mode = DELETE")
        talk.run("BEGIN EXCLUSIVE")
        let during = see("IDLE")
        #expect(during.isIncomplete && during.report.sessions.first?.activity == .idle && told.stops.isEmpty)
        talk.run("COMMIT")
        #expect(!see("IDLE").isIncomplete && told.stops.count == 1)
    }

    @Test mutating func oneThatGoesOnMeanwhileIsNotAskedOfTheTurnBefore() throws {
        see("RUNNING")
        talk.end(1)
        talk.run("PRAGMA journal_mode = DELETE")
        talk.run("BEGIN EXCLUSIVE")
        see("IDLE")
        #expect(!see("RUNNING").isIncomplete)
        talk.run("COMMIT")
        talk.end(4)
        see("IDLE")
        #expect(told.stops.isEmpty)
    }

    @Test mutating func withoutAFileATurnIsOverAllTheSame() throws {
        see("RUNNING")
        try FileManager.default.removeItem(at: talk.file)
        let ended = see("IDLE")
        #expect(ended.report.sessions.first?.activity == .idle && !ended.isIncomplete && told.stops.isEmpty)
    }

    @Test func theSourceTellsIt() async throws {
        let (stops, hand) = AsyncStream<TurnStop>.makeStream()
        let source = AntigravitySessionSource(home: home.url, programs: programs) { hand.yield($0) }
        list.put("a", status: "RUNNING")
        var reports = source.reports().makeAsyncIterator(), heard = stops.makeAsyncIterator()
        #expect(await reports.next()?.sessions.first?.activity == .working)
        talk.error(401)
        talk.end(1)
        list.put("a", status: "IDLE")
        #expect(await heard.next()?.cause == .signIn)
        #expect(await reports.next()?.sessions.first?.activity == .idle)
    }
}
