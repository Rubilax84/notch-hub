import Foundation
@testable import RemoteHosts
import Testing
import TestSupport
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
            if "HRCDGSXETPAL".utf8.contains(byte) {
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

    /// The label that has another agent's rules read it is taken for those agents alone that a helper names.
    @Test func tellsWhichAgentAsks() {
        #expect(read("NOTCH_LINKS=a\u{1F}/b\u{1E}\0\0{}") == Envelope(body: Data("{}".utf8), labels: ["NOTCH_LINKS": "a\u{1F}/b\u{1E}"]))
        #expect(read("NOTCH_PATIENCE=670\0CLAUDE_CODE_ENTRYPOINT=cli\0\0{}")
            == Envelope(body: Data("{}".utf8), labels: ["NOTCH_PATIENCE": "670", "CLAUDE_CODE_ENTRYPOINT": "cli"]))
        #expect(read("NOTCH_AGENT=codex\0\0{}") == Envelope(body: Data("{}".utf8), labels: ["NOTCH_AGENT": "codex"]))
        for other in ["", "Codex", "codex ", "claude", "codex=codex"] { #expect(read("NOTCH_AGENT=\(other)\0\0{}") == nil, "\(other)") }
        #expect(read("NOTCH_AGENT=codex\0NOTCH_AGENT=codex\0\0{}") == nil)
    }

    @Test(arguments: ["", "{}", "CLAUDE_CONFIG_DIR=a", "CLAUDE_CONFIG_DIR=a\0{}", "CLAUDE_CONFIG_DIR\0\0{}", "=a\0\0{}", "PATH=a\0\0{}",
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

struct HeldSessionListTests {
    private let time = Data([0, 0, 0, 0, 0, 0, 0x03, 0xE8]), now = Date(timeIntervalSince1970: 100)
    private let process = Data([0, 0, 0, 7, 1, 0, 0, 0, 0, 0, 0x10, 0x05, 0x90]), session = Data([0, 0, 0, 7, 0, 0, 0, 0, 0x21]) + Data(#"{"id":"s","cwd":"/w","command":0}"#.utf8)

    private func read(_ payload: Data) -> HeldSessionList? { HeldSessionList(reading: payload, at: now) }

    /// The same bytes stand in the tests of the helper.
    @Test func looksLikeThis() {
        #expect(read(time + [0, 1] + process + session) == HeldSessionList(
            [RemoteProcess(id: 7, hasTerminal: true, isOnItsOwn: false, started: Date(timeIntervalSince1970: 1050))],
            [HeldSession(holder: 7, isWorking: false, contents: Data(#"{"id":"s","cwd":"/w","command":0}"#.utf8))], lag: 99, made: Date(timeIntervalSince1970: 1)
        ))
        #expect(read(time + [0, 0]) == HeldSessionList([], [], lag: 99, made: Date(timeIntervalSince1970: 1)))
    }

    @Test func readsEachMark() {
        let service = Data([0, 0, 0, 8, 2] + [UInt8](repeating: 0, count: 8)), works = Data([0, 0, 0, 8, 1, 0, 0, 0, 0])
        #expect(read(time + [0, 2] + process + service + works)?.processes.last == RemoteProcess(id: 8, hasTerminal: false, isOnItsOwn: true, started: nil))
        #expect(read(time + [0, 2] + process + service + works)?.sessions == [HeldSession(holder: 8, isWorking: true, contents: Data())])
    }

    @Test func refusesWhatIsNotWhole() {
        let whole = time + [0, 1] + process + session, ends = [time.count + 2 + process.count, whole.count]
        for cut in 0..<whole.count where !ends.contains(cut) { #expect(read(whole.prefix(cut)) == nil, "\(cut)") }
        #expect(read(whole + [0]) == nil)
        for place in [time.count + 2, ends[0]] { // no process has such an id
            var nobody = whole
            nobody[place] = 0xFF
            #expect(read(nobody) == nil)
        }
    }

    @Test func refusesMoreThanAHelperTells() {
        func many(_ one: Data, _ count: Int) -> Data { (0..<count).reduce(Data()) { all, _ in all + one } }
        #expect(read(time + [0, 200] + many(process, 200) + many(session, 200))?.sessions.count == 200)
        #expect(read(time + [0, 201] + many(process, 201)) == nil)
        #expect(read(time + [0, 0] + many(session, 201)) == nil)
    }
}

/// The command as a server runs it, with a program that says as much as an earlier helper or a later one.
struct BridgeCommandTests {
    @Test(arguments: [(nil, "", "1"), ("2", "2", "1"), ("3", "3", "2"), ("4", "4", "3"), ("5", "5", "4"), ("12", "12", "4"), ("junk", "junk", "1"), ("-3", "-3", "1")] as [(String?, String, String)])
    func eachHelperIsStartedWithTheMessagesItKnows(number: String?, told: String, messages: String) throws {
        let home = try ScratchHome()
        let version = number.map { "echo '\($0)'" } ?? "exit 2" // the first one did not know the word
        let helper = try home.write(".notch-hub/notch-remote", "#!/bin/sh\ncase $1 in version) \(version);; *) echo \"$*\";; esac\n")
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: helper.path)
        for shell in ["/bin/dash", "/bin/bash", "/bin/zsh"] {
            let process = Process(), output = Pipe(), complaints = Pipe()
            process.executableURL = URL(filePath: shell)
            process.arguments = ["-c", RemoteCommand.bridge.text]
            process.environment = ["HOME": home.url.path, "PATH": "/usr/bin:/bin"]
            (process.standardOutput, process.standardError) = (output, complaints)
            try process.run()
            let said = try output.fileHandleForReading.readToEnd() ?? Data()
            #expect(String(decoding: said, as: UTF8.self) == "\nnotch-hub:helper=\(told)\nbridge \(messages)\n")
            #expect(try complaints.fileHandleForReading.readToEnd() ?? Data() == Data())
            var start = HelperStart()
            #expect(start.take(said)?.number == Int(told) ?? 0)
        }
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
        #expect(start.take(Data(count: 65_536)) == nil && !start.isTooLong)
        #expect(start.take(Data(count: 1)) == nil && start.isTooLong)
    }

    /// Two programs, one number.
    @Test func theHelperBesideThisHubIsTheNewest() throws {
        let source = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../helper/src/main.rs")
        #expect(try String(contentsOf: source, encoding: .utf8).contains("const NUMBER: u32 = \(HelperStart.newest);"))
    }
}
