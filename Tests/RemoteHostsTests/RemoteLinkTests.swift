import Foundation
@testable import RemoteHosts
import Testing
import TestSupport
import Transport

/// A link over a line whose other end the test holds.
@Suite(.timeLimit(.minutes(1)))
struct RemoteLinkTests {
    private let line = FakeLine(), clock = TestClock()
    private let link: RemoteLink
    private let running: Task<RemoteLink.End, Never>

    init() throws {
        let clock = LinkClock(clock) { Date(timeIntervalSince1970: 1000) }
        link = try #require(RemoteLink(line, hello: Self.hello("/home/dev"), clock: clock))
        running = Task { [link, line] in await link.run(FrameReader(line, clock: clock)) }
    }

    private static func hello(_ home: String) -> RemoteFrame { RemoteFrame(kind: .hello, payload: Data(home.utf8)) }

    /// The next request as the hub gets it.
    private func received(_ events: inout AsyncStream<ServerEvent>.Iterator) async throws -> (connection: any Connection, message: Data) {
        guard case .received(let connection, let message) = await events.next() else { throw CocoaError(.featureUnsupported) }
        return (connection, message)
    }

    private func closed(_ events: inout AsyncStream<ServerEvent>.Iterator) async -> UUID? {
        guard case .closed(let id) = await events.next() else { return nil }
        return id
    }

    private func asked(_ number: UInt8, _ events: inout AsyncStream<ServerEvent>.Iterator) async throws -> any Connection {
        line.bring(.request, .id(number), "\0{}")
        return try await received(&events).connection
    }

    /// An empty one, with its time.
    private func bringList() { line.bring(RemoteFrame(kind: .sessions, payload: Data(count: 8)).bytes!) }

    // MARK: Answers

    @Test(arguments: [(RemoteFrame.Kind.delivered, WriteOutcome.complete), (.notOpen, .nothing)])
    func anAnswerGoesToItsOwnRequestAndTheHelperTellsWhatBecameOfIt(kind: RemoteFrame.Kind, outcome: WriteOutcome) async throws {
        var events = link.requests.makeAsyncIterator()
        line.bring(.request, .id(1), "CLAUDE_CODE_ENTRYPOINT=cli\0\0{}")
        let (first, message) = try await received(&events)
        #expect(try Envelope(decoding: message) == Envelope(body: Data("{}".utf8), labels: ["CLAUDE_CODE_ENTRYPOINT": "cli"]))
        let second = try await asked(2, &events)

        async let result = first.reply(Data("yes".utf8))
        #expect(await eventually { !line.sent.isEmpty })
        #expect(await first.reply(Data("no".utf8)) == .nothing) // once is once
        line.bring(kind == .delivered ? .notOpen : .delivered, .id(2)) // of one that was given no answer it says nothing
        line.bring(kind, .id(9))
        line.bring(kind, .id(1))
        #expect(await result == outcome)
        #expect(await closed(&events) == first.id)
        #expect(line.sent == [RemoteFrame(kind: .answer, id: .id(1), payload: Data("yes".utf8))])
        first.close()
        #expect(await first.reply(Data("yes".utf8)) == .nothing)

        async let other = second.reply(Data("no".utf8))
        #expect(await eventually { line.sent.count == 2 })
        line.bring(.delivered, .id(2))
        #expect(await other == .complete)
        #expect(line.sent.last == RemoteFrame(kind: .answer, id: .id(2), payload: Data("no".utf8)))
    }

    @Test func anAnswerOfWhichNothingIsHeardIsUncertain() async throws {
        var events = link.requests.makeAsyncIterator()
        let connection = try await asked(1, &events)
        async let result = connection.reply(Data("yes".utf8))
        #expect(await eventually { clock.sleeping == 2 }) // the pulse and this
        clock.advance(by: .milliseconds(4999))
        line.bring(.left, .id(1)) // it may have had its answer before
        #expect(await eventually { clock.sleeping == 2 })
        clock.advance(by: .milliseconds(1))
        #expect(await result == .partial)
        #expect(await closed(&events) == connection.id)
        line.bring(.delivered, .id(1)) // too late to be of use, and no harm
        #expect(!line.isOver)
    }

    @Test func aLineThatEndsLeavesAnAnswerUncertainAndClosesTheOthers() async throws {
        var events = link.requests.makeAsyncIterator()
        let first = try await asked(1, &events), second = try await asked(2, &events)
        async let result = first.reply(Data("yes".utf8))
        #expect(await eventually { !line.sent.isEmpty })
        line.stop()
        #expect(await result == .partial)
        let over = [await closed(&events), await closed(&events)]
        #expect(Set(over) == [first.id, second.id])
        #expect(await events.next() == nil)
        #expect(await second.reply(Data("yes".utf8)) == .nothing)
        #expect(await running.value == .over)
    }

    /// What is cut would have the next message read as the rest of it.
    @Test(arguments: [WriteOutcome.partial, .nothing])
    func aLineThatDoesNotTakeAnAnswerIsLeft(outcome: WriteOutcome) async throws {
        var events = link.requests.makeAsyncIterator()
        let connection = try await asked(1, &events)
        #expect(await eventually { line.signs == 1 }) // a sign that does not get through would end it too
        line.jam(outcome)
        #expect(await connection.reply(Data("yes".utf8)) == outcome)
        #expect(line.isOver)
        #expect(await closed(&events) == connection.id)
        #expect(await events.next() == nil)
    }

    @Test func anAnswerWithoutRoomIsNotSent() async throws {
        var events = link.requests.makeAsyncIterator()
        let connection = try await asked(1, &events)
        #expect(await connection.reply(Data(count: RemoteFrame.most)) == .nothing)
        #expect(line.sent.isEmpty && !line.isOver)
        #expect(await closed(&events) == connection.id)
    }

    // MARK: Without an answer

    @Test func whoIsLetGoIsLetGoOnce() async throws {
        var events = link.requests.makeAsyncIterator()
        let connection = try await asked(1, &events)
        connection.close()
        connection.close()
        #expect(await closed(&events) == connection.id)
        #expect(line.sent == [RemoteFrame(kind: .letGo, id: .id(1))])
        #expect(await connection.reply(Data("yes".utf8)) == .nothing)
        #expect(line.sent.count == 1)
    }

    @Test func closingDoesNotTakeBackAnAnswer() async throws {
        var events = link.requests.makeAsyncIterator()
        let connection = try await asked(1, &events)
        async let result = connection.reply(Data("yes".utf8))
        #expect(await eventually { !line.sent.isEmpty })
        connection.close()
        line.bring(.delivered, .id(1))
        #expect(await result == .complete)
        #expect(line.sent.map(\.kind) == [.answer])
    }

    @Test func whoHasLeftCannotBeAnswered() async throws {
        var events = link.requests.makeAsyncIterator()
        let connection = try await asked(1, &events)
        line.bring(.left, .id(7)) // nobody we know
        line.bring(.left, .id(1))
        #expect(await closed(&events) == connection.id)
        #expect(await connection.reply(Data("yes".utf8)) == .nothing)
        #expect(line.sent.isEmpty)
    }

    // MARK: What a server may do

    @Test func whatIsNotUnderstoodGoesBackAtOnce() async throws {
        var events = link.requests.makeAsyncIterator()
        line.bring(.request, .id(1), "NOTCH_AGENT=other\0\0{}")
        _ = try await asked(2, &events)
        #expect(line.sent == [RemoteFrame(kind: .letGo, id: .id(1))])
    }

    @Test func moreAtOnceThanAHelperLetsInGoBack() async throws {
        var events = link.requests.makeAsyncIterator()
        var connections: [any Connection] = []
        for number in 1...32 { connections.append(try await asked(UInt8(number), &events)) }
        line.bring(.request, .id(33), "\0{}")
        #expect(await eventually { line.sent == [RemoteFrame(kind: .letGo, id: .id(33))] })
        connections[0].close()
        _ = try await { guard await closed(&events) != nil else { throw CocoaError(.featureUnsupported) } }()
        _ = try await asked(34, &events)
        #expect(line.sent.count == 2)
    }

    @Test func moreInAMinuteThanAnybodyAnswersGoBack() async throws {
        var events = link.requests.makeAsyncIterator()
        for number in 1...60 {
            let connection = try await asked(UInt8(number), &events)
            line.bring(.left, .id(UInt8(number)))
            #expect(await closed(&events) == connection.id)
        }
        line.bring(.request, .id(61), "\0{}")
        #expect(await eventually { line.sent == [RemoteFrame(kind: .letGo, id: .id(61))] })
        var lists = link.sessions.makeAsyncIterator()
        for _ in 0..<4 { // the line lives on while it is heard
            clock.advance(by: .seconds(15))
            bringList()
            #expect(await lists.next()?.records == [])
        }
        _ = try await asked(62, &events)
    }

    @Test(arguments: [
        [RemoteFrame(kind: .request, id: .id(1), payload: Data([0])), RemoteFrame(kind: .request, id: .id(1), payload: Data([0]))], // an id comes once
        [RemoteFrame(kind: .request, payload: Data([0]))], [RemoteFrame(kind: .hello, payload: Data("/".utf8))], [RemoteFrame(kind: .answer, id: .id(1))],
        [RemoteFrame(kind: .letGo, id: .id(1))], [RemoteFrame(kind: .sessions, payload: Data([1]))], [RemoteFrame(kind: .heldSessions, payload: Data(count: 8))],
    ])
    func whoBreaksTheRulesIsLeft(frames: [RemoteFrame]) async throws {
        frames.forEach { line.bring($0.bytes!) }
        try #require(await eventually { line.isOver }) // or the next line would wait for ever
        #expect(await running.value == .over)
        #expect(line.isOver)
    }

    @Test func nonsenseEndsIt() async {
        line.bring(Data("Welcome to dev-vm!\n".utf8))
        #expect(await running.value == .over)
        #expect(line.isOver)
    }

    @Test func aServerThatNeverStopsTalkingIsLeft() async {
        for _ in 0..<1001 { line.bring(.alive) }
        #expect(await running.value == .over)
    }

    @Test func aServerThatSendsWithoutEndIsLeft() async {
        let piece = RemoteFrame(kind: .left, payload: Data(count: 1_048_576)).bytes!
        for _ in 0..<63 { line.bring(piece) }
        bringList()
        var lists = link.sessions.makeAsyncIterator()
        #expect(await lists.next()?.records == [], "that much is all right")
        line.bring(piece)
        #expect(await running.value == .over)
    }

    // MARK: The rest

    @Test func passesOnTheSessions() async {
        var lists = link.sessions.makeAsyncIterator()
        bringList()
        #expect(await lists.next()?.records == [])
        line.bring(RemoteFrame(kind: .sessions, payload: Data([0, 0, 0, 0, 0, 0, 0x03, 0xE8, 0, 0, 0, 7] + [UInt8](repeating: 0, count: 13))).bytes!)
        #expect(await lists.next() == SessionList([SessionRecord(processID: 7, isPrinting: false, start: 0, contents: Data())], lag: 999))
        line.stop()
        #expect(await lists.next() == nil)
    }

    /// Neither list says anything of the other.
    @Test func passesOnTheSessionsThatAreHeld() async {
        var lists = link.sessions.makeAsyncIterator(), held = link.heldSessions.makeAsyncIterator()
        line.bring(RemoteFrame(kind: .heldSessions, payload: Data(count: 10)).bytes!)
        #expect(await held.next() == HeldSessionList([], [], lag: 1000, made: Date(timeIntervalSince1970: 0)))
        bringList()
        #expect(await lists.next()?.records == [])
        line.stop()
        #expect(await held.next() == nil)
        #expect(await lists.next() == nil)
    }

    @Test func passesOnThatATurnWasStopped() async {
        var stops = link.notices.makeAsyncIterator()
        line.bring(.notice, RemoteFrame.nobody, #"{"session_id":"s"}"#)
        #expect(await stops.next() == Data(#"{"session_id":"s"}"#.utf8))
        line.bring(RemoteFrame(kind: .notice, payload: Data(count: 1025)).bytes!) // of any process there, by a helper of before: no reason to hang up
        line.bring(RemoteFrame(kind: .notice, payload: Data(count: 1024)).bytes!)
        #expect(await stops.next()?.count == 1024 && line.sent.isEmpty, "whatever it says, nobody is answered")
        line.stop()
        #expect(await stops.next() == nil)
    }

    @Test func anotherHubMayTakeItOver() async {
        line.bring(.takenOver)
        #expect(await running.value == .takenOver)
        #expect(line.isOver)
    }

    @Test func aFirstWordThatIsNoHelloMakesNoLink() {
        let clock = LinkClock(clock)
        let long = "/" + String(repeating: "a", count: Int(PATH_MAX))
        for hello in [nil, RemoteFrame(kind: .alive), RemoteFrame(kind: .sessions, payload: Data("/".utf8)), Self.hello(""), Self.hello("home"), Self.hello(long),
                      RemoteFrame(kind: .hello, payload: Data([0x2F, 0xFF]))] {
            #expect(RemoteLink(line, hello: hello, clock: clock) == nil)
        }
        #expect(link.home.path(percentEncoded: false) == "/home/dev/")
    }
}

@Suite(.timeLimit(.minutes(1)))
struct PulseTests {
    private let line = FakeLine(), clock = TestClock()

    @Test func givesASignEveryFiveSecondsAndLeavesALineThatIsSilentForTwenty() async {
        let pulse = Pulse(line, clock: LinkClock(clock))
        let beating = Task { await pulse.beat() }
        #expect(await eventually { line.signs == 1 && clock.sleeping == 1 })
        clock.advance(by: .milliseconds(4999))
        try? await Task.sleep(for: .milliseconds(20))
        #expect(line.signs == 1)
        for sign in 2...4 {
            clock.advance(by: sign == 2 ? .milliseconds(1) : .seconds(5))
            #expect(await eventually { line.signs == sign && clock.sleeping == 1 })
        }
        clock.advance(by: .milliseconds(3000)) // 18 s
        pulse.heard()
        clock.advance(by: .seconds(2)) // 20 s
        #expect(await eventually { line.signs == 5 && clock.sleeping == 1 })
        #expect(!line.isOver)
        for sign in 6...8 {
            clock.advance(by: .seconds(5))
            #expect(await eventually { line.signs == sign && clock.sleeping == 1 })
        }
        clock.advance(by: .milliseconds(2999)) // nearly 20 s after the last word
        try? await Task.sleep(for: .milliseconds(20))
        #expect(!line.isOver)
        clock.advance(by: .milliseconds(1))
        #expect(await eventually { line.isGivenUp })
        await beating.value
    }

    /// A long request on a slow connection: no message is whole for longer than a helper may be silent.
    @Test func aPartOfSomethingLongIsASignToo() async throws {
        let link = try #require(RemoteLink(line, hello: RemoteFrame(kind: .hello, payload: Data("/home/dev".utf8)), clock: LinkClock(clock)))
        let running = Task { [clock, line] in await link.run(FrameReader(line, clock: LinkClock(clock))) }
        #expect(await eventually { line.signs == 1 && clock.sleeping == 1 })
        let long = try #require(RemoteFrame(kind: .request, id: .id(1), payload: Data("\0".utf8) + Data(repeating: 97, count: 1000)).bytes)
        var rest = long
        for sign in 2...9 { // 40 s
            line.bring(rest.prefix(100))
            rest = Data(rest.dropFirst(100))
            #expect(await eventually { !line.hasNews })
            clock.advance(by: .seconds(5))
            #expect(await eventually { line.signs == sign && clock.sleeping == 1 })
        }
        #expect(!line.isOver)
        line.bring(rest)
        for await event in link.requests { if case .received = event { break } }
        line.stop()
        _ = await running.value
        #expect(!line.isGivenUp)
    }

    @Test func endsWhenItIsCancelled() async {
        let beating = Task { [clock, line] in await Pulse(line, clock: LinkClock(clock)).beat() }
        #expect(await eventually { clock.sleeping == 1 })
        beating.cancel()
        await beating.value
        #expect(!line.isOver)
    }

    @Test func aSignThatDoesNotGetThroughEndsTheLine() async {
        line.jam(.nothing)
        let beating = Task { [clock, line] in await Pulse(line, clock: LinkClock(clock)).beat() }
        #expect(await eventually { line.isOver })
        beating.cancel()
        await beating.value
    }
}
