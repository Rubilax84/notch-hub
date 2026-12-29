import Foundation
@testable import RemoteHosts
import Testing
import Transport

struct RemoteHostTests {
    @Test(arguments: ["dev-vm", "dev@dev-vm.example.com", "10.0.0.7", "my_box", "A1", String(repeating: "a", count: 255)])
    func takesAName(typed: String) { #expect(RemoteHost(typed)?.name == typed) }

    @Test(arguments: [
        "", "-oProxyCommand=x", "-", "a b", "a;b", "$(x)", "a\n", "a/b", "host:22", "ssh://a", "d\u{0435}v", "é", "٣", "a\u{0}", "%h", "~a", String(repeating: "a", count: 256),
    ])
    func refusesWhatIsNone(typed: String) { #expect(RemoteHost(typed) == nil) }
}

struct RemoteFrameTests {
    private func read(_ bytes: Data) throws -> RemoteFrame? {
        var parser = RemoteFrameParser()
        parser.append(bytes)
        return try parser.next()
    }

    /// The same bytes stand in the tests of the helper.
    @Test func looksLikeThis() throws {
        let frame = RemoteFrame(kind: .request, id: Data("0123456789abcdef".utf8), payload: Data("\0{}".utf8))
        #expect(frame.bytes == Data([0, 0, 0, 0x14]) + Data("R0123456789abcdef\0{}".utf8))
        #expect(try read(#require(frame.bytes)) == frame)
    }

    @Test func knowsTheKindsOfTheHelperAndNoOther() throws {
        for byte in UInt8.min...UInt8.max {
            let bytes = Data([0, 0, 0, 17, byte]) + RemoteFrame.nobody
            if "HRCDGSTPAL".utf8.contains(byte) {
                #expect(try read(bytes)?.kind.rawValue == byte)
            } else {
                #expect(throws: RemoteFrameParser.Fault.self) { try read(bytes.prefix(5)) } // before the rest is there
            }
        }
    }

    @Test(arguments: [0, 16, RemoteFrame.most + 1, 0xFFFF_FFFF])
    func aLengthOutOfBoundsFailsAtOnce(length: Int) {
        let bytes = Data([24, 16, 8, 0].map { UInt8(truncatingIfNeeded: length >> $0) })
        #expect(throws: RemoteFrameParser.Fault.self) { try read(bytes) }
    }

    @Test func theLargestIsReadAndALargerOneIsNotMade() throws {
        let room = RemoteFrame.most - RemoteFrame.headSize
        let frame = RemoteFrame(kind: .answer, payload: Data(count: room))
        #expect(try read(#require(frame.bytes)) == frame)
        #expect(RemoteFrame(kind: .answer, payload: Data(count: room + 1)).bytes == nil)
    }

    /// However the bytes are cut, also when many messages come at once.
    @Test(arguments: [1, 2, 7, 21, 1000])
    func putsPiecesTogether(size: Int) throws {
        let frames = (0..<20).map { RemoteFrame(kind: .request, id: .id($0), payload: Data(count: Int($0) * 3)) }
        var rest = frames.reduce(Data()) { $0 + $1.bytes! }, parser = RemoteFrameParser(), found: [RemoteFrame] = []
        while !rest.isEmpty {
            parser.append(rest.prefix(size))
            rest = rest.dropFirst(size)
            while let frame = try parser.next() { found.append(frame) }
        }
        #expect(found == frames)
    }
}

struct RequestPayloadTests {
    private func read(_ text: String) -> Envelope? { Envelope(reading: Data(text.utf8)) }

    /// The same bytes stand in the tests of the helper.
    @Test func tellsWhoAsksAndWhat() {
        #expect(read("CLAUDE_CONFIG_DIR=/home/dev/.claude-work\0CLAUDE_CODE_ENTRYPOINT=cli\0\0{}")
            == Envelope(body: Data("{}".utf8), labels: ["CLAUDE_CONFIG_DIR": "/home/dev/.claude-work", "CLAUDE_CODE_ENTRYPOINT": "cli"]))
        #expect(read("\0{}") == Envelope(body: Data("{}".utf8), labels: [:]))
        #expect(read("CLAUDE_CONFIG_DIR=a=b\0\0a\0b")
            == Envelope(body: Data("a\0b".utf8), labels: ["CLAUDE_CONFIG_DIR": "a=b"]))
    }

    /// Among them the label that would have another agent's rules read it.
    @Test(arguments: ["", "{}", "CLAUDE_CONFIG_DIR=a", "CLAUDE_CONFIG_DIR=a\0{}", "CLAUDE_CONFIG_DIR\0\0{}", "NOTCH_AGENT=codex\0\0{}", "=a\0\0{}",
                      "CLAUDE_CONFIG_DIR=a\0CLAUDE_CONFIG_DIR=b\0\0{}"])
    func refusesWhatIsNotUnderstood(text: String) { #expect(read(text) == nil) }

    @Test func aLabelThatIsNoTextIsRefused() {
        #expect(Envelope(reading: Data("CLAUDE_CONFIG_DIR=".utf8) + [0xFF, 0, 0] + Data("{}".utf8)) == nil)
    }
}

struct SessionRecordTests {
    private let one = Data([0, 0, 0, 7, 0, 0, 0, 0, 0, 0, 0, 0x13, 0x88, 0, 0, 0, 2]) + Data("{}".utf8)

    @Test func readsAList() {
        let two = Data([0, 0, 1, 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        #expect([SessionRecord](reading: one + two) == [
            SessionRecord(processID: 7, isPrinting: false, start: 5000, contents: Data("{}".utf8)),
            SessionRecord(processID: 256, isPrinting: true, start: 1 << 56, contents: Data()),
        ])
        #expect([SessionRecord](reading: Data()) == [])
    }

    @Test func refusesWhatIsNotWhole() {
        for cut in 1..<one.count { #expect([SessionRecord](reading: one.prefix(cut)) == nil, "\(cut)") }
        #expect([SessionRecord](reading: one + [0]) == nil)
        var vast = one
        vast[13] = 0xFF // a length that is not there
        #expect([SessionRecord](reading: vast) == nil)
        var nobody = one
        nobody[0] = 0xFF // no process has such an id
        #expect([SessionRecord](reading: nobody) == nil)
    }

    @Test func refusesMoreThanAHelperTells() {
        let some = (0..<200).reduce(Data()) { all, _ in all + one }
        #expect([SessionRecord](reading: some)?.count == 200)
        #expect([SessionRecord](reading: some + one) == nil)
    }
}

struct SessionListTests {
    /// The same bytes stand in the tests of the helper.
    @Test func theTimeStandsBeforeTheList() {
        let list = SessionList(reading: Data([0, 0, 1, 2, 3, 4, 5, 6]), at: Date(timeIntervalSince1970: Double(0x0102_0304_0506) / 1000 + 90))
        #expect(list?.records == [] && abs((list?.lag ?? 0) - 90) < 0.001)
    }

    @Test func withoutATimeItIsNone() {
        for size in 0..<8 { #expect(SessionList(reading: Data(count: size), at: .now) == nil) }
        #expect(SessionList(reading: Data(count: 9), at: .now) == nil)
    }

    @Test(arguments: [UInt8(0), 0xFF])
    func anAbsurdTimeIsOnlyANumber(byte: UInt8) {
        #expect(SessionList(reading: Data(repeating: byte, count: 8), at: .now)?.lag.isFinite == true)
    }
}

struct AllowanceTests {
    @Test func isNewEachMinute() {
        let start = ContinuousClock.now
        var allowance = Allowance(5, from: start)
        let asked = [(3, 0), (3, 0), (2, 0), (1, 59), (5, 60), (1, 119), (1, 120)]
        #expect(asked.map { allowance.take($0.0, at: start + .seconds($0.1)) } == [true, false, true, false, true, false, true])
    }
}

struct ReconnectionTests {
    @Test func waitsLongerEachTimeAndShortAgainAfterAWhile() {
        var reconnection = Reconnection()
        let lasted: [Duration?] = [nil, nil, .seconds(59), nil, nil, nil, .seconds(60), nil, .seconds(3600), .seconds(1)]
        let pauses = lasted.map { reconnection.pause(after: $0) }
        #expect(pauses == [2, 5, 15, 30, 60, 60, 2, 5, 2, 5].map(Duration.seconds))
    }
}

struct HelperStartTests {
    /// However the line is cut into pieces.
    @Test(arguments: [1, 2, 7, 1000])
    func findsWhereTheHelperBegins(size: Int) {
        let all = Array("hi\nnotch-hub:helper=12\nABC".utf8)
        var start = HelperStart(), number: Int?, rest = Data()
        for from in stride(from: 0, to: all.count, by: size) {
            let piece = Data(all[from..<min(from + size, all.count)])
            if number != nil { rest += piece } else if let found = start.take(piece) { (number, rest) = found }
        }
        #expect(number == 12 && rest == Data("ABC".utf8))
    }

    @Test func aGreetingHasItsLimit() {
        var start = HelperStart()
        #expect(start.take(Data(count: HelperStart.most)) == nil && !start.isTooLong)
        #expect(start.take(Data(count: 1)) == nil && start.isTooLong)
    }

    /// Two programs, one number.
    @Test func theHelperBesideThisHubIsTheNewest() throws {
        let source = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../helper/src/main.rs")
        #expect(try String(contentsOf: source, encoding: .utf8).contains("const NUMBER: u32 = \(HelperStart.newest);"))
    }
}
