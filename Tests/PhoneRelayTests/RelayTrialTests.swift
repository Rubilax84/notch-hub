import Foundation
@testable import PhoneRelay
import PhoneWords
import Testing
import TestSupport

/// The Mac's side against the relay's own code, which Node runs on this Mac with a Telegram that is none. Skipped where there is no Node that runs
/// TypeScript: what the relay answers is then only what PhoneRelayTests says it does.
@Suite(.timeLimit(.minutes(1)), .enabled(if: RunningRelay.canRun, "Node 24 or newer is not here"))
struct RelayTrialTests {
    private let relay: RunningRelay, line: PhoneRelay

    init() async throws {
        relay = try RunningRelay()
        line = PhoneRelay(at: relay.address)
    }

    private func failure(_ act: () async throws(PhoneFailure) -> Void) async -> PhoneFailure? {
        do throws(PhoneFailure) { try await act(); return nil } catch { return error }
    }

    private func sending(_ fact: PhoneFact = PhoneFact(.claude, .test), by secret: PhoneSecret) async -> PhoneFailure? {
        await failure { () async throws(PhoneFailure) in try await line.send(PhoneMessage(fact), by: secret) }
    }

    private static func others(_ count: Int) -> [PhoneFact] { Array(repeating: PhoneFact(.codex, .waits(nil)), count: count) }

    private func connect() async throws -> PhoneSecret {
        let offer = try await line.offer(), code = try #require(offer.address.absoluteString.split(separator: "=").last)
        #expect(try await line.state(of: offer.secret) == .waiting)
        #expect(try await relay.trial("write", "/start \(code)").contains("Connected"))
        #expect(try await line.state(of: offer.secret) == .connected(name: "Anna"))
        return offer.secret
    }

    @Test func fromTheLinkToTheMessage() async throws {
        let secret = try await connect()
        try await line.send(PhoneMessage(PhoneFact(.claude, .waits(.command), in: "/work/shop"), and: Self.others(2)), by: secret)
        #expect(await sending(by: secret) == .soon)
        _ = try await relay.trial("pass", "10")
        try await line.send(PhoneMessage(PhoneFact(.codex, .failed(.limit), in: "/work/call 5551 2034")), by: secret)
        #expect(try await relay.trial("sent") == #"["Claude wants to run a command\nProject: shop\nAnd 2 more agents.","Codex has stopped. It has reached a limit."]"#)
    }

    /// The name of a session as it arrives, also one that is as long as it may be and has four bytes for a sign.
    @Test func aSessionIsNamedOnItsOwnLine() async throws {
        let secret = try await connect(), long = String(repeating: "\u{10428}", count: 20) + " " + String(repeating: "\u{10428}", count: 19)
        var said: [String] = []
        for title in ["Checkout tests", "Перевірка кошика: 🚀 етап 2", "evil.example/a @evil", long] {
            try await line.send(PhoneMessage(PhoneFact(.claude, .waits(.command), in: "/work/shop", titled: title), and: Self.others(9)), by: secret)
            _ = try await relay.trial("pass", "10")
            said = try JSONDecoder().decode([String].self, from: Data(try await relay.trial("sent").utf8))
        }
        #expect(said == ["Checkout tests", "Перевірка кошика етап 2", "evil example a evil", long].map { "Claude wants to run a command\nChat: \($0)\nAnd 9 more agents." })
    }

    /// Each fact the Mac can send is one the relay takes.
    @Test func everyFactIsUnderstood() async throws {
        let secret = try await connect()
        let matters: [PhoneFact.Matter] = [.test, .waits(nil), .failed(nil)] + PhoneFact.What.allCases.map { .waits($0) } + PhoneFact.Why.allCases.map { .failed($0) }
        for (place, matter) in matters.enumerated() {
            _ = try await relay.trial("pass", "10")
            let agents = PhoneFact.Agent.allCases
            #expect(await sending(PhoneFact(agents[place % agents.count], matter, in: "/work/shop"), by: secret) == nil, "\(matter)")
        }
        let sent = try JSONDecoder().decode([String].self, from: Data(try await relay.trial("sent").utf8))
        #expect(sent.count == matters.count && Set(sent).count == matters.count)
    }

    @Test func aQuestionArrivesInItsWords() async throws {
        let secret = try await connect()
        try await line.send(PhoneMessage(PhoneFact(.claude, .waits(.question), titled: "Checkout tests", asking: "Яку базу взяти: shop.example?")), by: secret)
        #expect(try await relay.trial("sent") == #"["Claude has a question\nChat: Checkout tests\nQuestion: Яку базу взяти shop example?"]"#)
    }

    @Test func buildsReviewsAndStartsAreUnderstood() async throws {
        let secret = try await connect(), agent = PhoneFact(.claude, .waits(nil))
        for message in [
            PhoneMessage(.build(in: "acme/shop"), and: [.build(in: nil), .build(in: nil)]), PhoneMessage(.review(in: "acme/shop"), and: [.review(in: nil)]), PhoneMessage(.start(of: .claude, in: "~/shop"), and: [.review(in: nil), .build(in: nil)]),
            PhoneMessage(.start(of: nil, in: nil)), PhoneMessage(agent, and: [agent, agent]),
        ] {
            try await line.send(message, by: secret)
            _ = try await relay.trial("pass", "10")
        }
        #expect(try JSONDecoder().decode([String].self, from: Data(try await relay.trial("sent").utf8)) == [
            "A build has failed\nProject: shop\nAnd 2 more builds.", "A review is waiting for you\nProject: shop\nAnd one more review.", "envai has stopped the start of Claude\nProject: shop\nAnd 2 more.",
            "envai has stopped the start of an agent", "Claude is waiting for you\nAnd 2 more agents.",
        ])
    }

    @Test func sixtyADay() async throws {
        let secret = try await connect()
        for _ in 0..<60 {
            _ = try await relay.trial("pass", "10")
            #expect(await sending(by: secret) == nil)
        }
        _ = try await relay.trial("pass", "10")
        #expect(await sending(by: secret) == .day)
    }

    @Test func whateverEndsItInTheChatIsSeen() async throws {
        let stopped = try await connect()
        _ = try await relay.trial("write", "/stop")
        #expect(await sending(by: stopped) == .notLinked)
        #expect(await failure { () async throws(PhoneFailure) in _ = try await line.state(of: stopped) } == .notLinked)
        let blocked = try await connect()
        _ = try await relay.trial("next", "failed")
        #expect(await sending(by: blocked) == .refused)
        _ = try await relay.trial("pass", "10")
        _ = try await relay.trial("next", "blocked")
        #expect(await sending(by: blocked) == .blocked)
        #expect(try await relay.trial("links") == "0")
    }

    @Test func aLinkThatIsGivenUpCannotBeTaken() async throws {
        let offer = try await line.offer(), code = try #require(offer.address.absoluteString.split(separator: "=").last)
        #expect(await sending(by: offer.secret) == .notLinked, "nobody has taken it yet")
        try await line.remove(offer.secret)
        try await line.remove(offer.secret)
        #expect(try await relay.trial("write", "/start \(code)").contains("used already"))
        #expect(try await relay.trial("links") == "0")
    }
}

/// relay/test/support/server.ts in a process of its own. It ends with the test: it hears that its input is closed.
private final class RunningRelay: @unchecked Sendable { // set up once, then only read
    static let canRun: Bool = {
        let node = Process(), said = Pipe()
        (node.executableURL, node.arguments, node.standardOutput, node.standardError) = (URL(filePath: "/usr/bin/env"), ["node", "--version"], said, FileHandle.nullDevice)
        guard (try? node.run()) != nil else { return false }
        let version = String(decoding: said.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return version.firstMatch(of: /v(\d+)/).flatMap { Int($0.1) } ?? 0 >= 24
    }()

    let address: URL
    private let node = Process(), input = Pipe()

    init() throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../relay/test/support/server.ts").standardizedFileURL, output = Pipe()
        (node.executableURL, node.arguments) = (URL(filePath: "/usr/bin/env"), ["node", "--no-warnings", file.path])
        (node.standardInput, node.standardOutput) = (input, output)
        try node.run()
        let port = String(decoding: output.fileHandleForReading.availableData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        address = try #require(Int(port).flatMap { URL(string: "http://127.0.0.1:\($0)") })
    }

    deinit { try? input.fileHandleForWriting.close() }

    /// What a person, Telegram or time does.
    func trial(_ name: String, _ words: String = "") async throws -> String {
        var request = URLRequest(url: address.appending(path: "trial/\(name)"))
        (request.httpMethod, request.httpBody) = ("POST", Data(words.utf8))
        return String(decoding: try await URLSession.shared.data(for: request).0, as: UTF8.self)
    }
}
