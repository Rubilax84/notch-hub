import Foundation
@testable import PhoneRelay
import PhoneWords
import Testing
import TestSupport

@Suite(.timeLimit(.minutes(1)))
struct PhoneRelayTests {
    private static let word = String(String(repeating: "aB3_-", count: 9).prefix(43))
    private let secret = PhoneSecret(word)!

    private func failure(_ act: () async throws(PhoneFailure) -> Void) async -> PhoneFailure? {
        do throws(PhoneFailure) { try await act(); return nil } catch { return error }
    }

    private static func others(_ count: Int) -> [PhoneFact] { Array(repeating: PhoneFact(.claude, .waits(nil)), count: count) }

    // MARK: Where it is

    @Test(arguments: [("https://phone.example.com", true), ("https://phone.example.com/", true), ("http://phone.example.com", false), ("http://127.0.0.1:80", false), ("phone.example.com", false), ("https://", false), ("", false), (nil, false)] as [(String?, Bool)])
    func onlyASafeLineCounts(text: String?, counts: Bool) { #expect((PhoneRelay(named: text) != nil) == counts) }

    @Test(arguments: [("<dict/>", false), ("<dict><key>NotchPhoneRelay</key><string>https://phone.example.com</string></dict>", true)])
    func anAppWithoutAnAddressHasNone(facts: String, isThere: Bool) throws {
        let folder = try ScratchFolder(), app = folder.file("Hub.app")
        try FileManager.default.createDirectory(at: app.appending(path: "Contents"), withIntermediateDirectories: true)
        try Data("<plist>\(facts)</plist>".utf8).write(to: app.appending(path: "Contents/Info.plist"))
        #expect((PhoneRelay(of: try #require(Bundle(url: app))) != nil) == isThere)
    }

    // MARK: What goes over the line

    @Test func itAsksAsTheRelayWantsAndSaysNothingMore() async throws {
        let server = try await SmallServer(200, #"{"state":"waiting"}"#), relay = PhoneRelay(at: server.address)
        #expect(try await relay.state(of: secret) == .waiting)
        try await relay.send(PhoneMessage(PhoneFact(.codex, .waits(.command), in: "/work/shop-api"), and: Self.others(2)), by: secret)
        _ = try? await relay.offer()
        try? await relay.remove(secret)
        let asked = server.asked
        #expect(asked.map { $0.components(separatedBy: "\r\n")[0] } == ["GET /phone/link HTTP/1.1", "POST /phone/event HTTP/1.1", "POST /phone/link HTTP/1.1", "DELETE /phone/link HTTP/1.1"])
        #expect(asked.map { $0.contains("Authorization: Bearer \(Self.word)\r\n") } == [true, true, false, true])
        #expect(asked.allSatisfy { $0.contains("User-Agent: NotchHub\r\n") && $0.contains("Accept-Language: en\r\n") && !$0.contains("Cookie") })
        #expect(asked.count == 4 && asked[2].hasSuffix("\r\n\r\n"), "no body for a new link")
        #expect(event(asked[1]) == ["v": 1, "kind": "waits", "agent": "codex", "what": "command", "more": 2, "project": "shop api"])
    }

    @Test func onlyWhatIsKnownIsTold() async throws {
        let facts: [(PhoneFact, Int, NSDictionary)] = [
            (PhoneFact(.claude, .waits(nil)), 0, ["v": 1, "kind": "waits", "agent": "claude"]),
            (PhoneFact(.antigravity, .failed(nil), in: "/work/press allow"), 9, ["v": 1, "kind": "failed", "agent": "antigravity", "more": 9]),
            (PhoneFact(.claude, .failed(.signIn), in: "/Users/anna"), 0, ["v": 1, "kind": "failed", "agent": "claude", "why": "signIn"]),
            (PhoneFact(.claude, .test), 0, ["v": 1, "kind": "test", "agent": "claude"]),
            (PhoneFact(.claude, .waits(nil), titled: "Перевірка @кошика"), 0, ["v": 1, "kind": "waits", "agent": "claude", "chat": "Перевірка кошика"]),
            (PhoneFact(.claude, .waits(nil), in: "/work/shop", titled: "Checkout tests"), 0, ["v": 1, "kind": "waits", "agent": "claude", "chat": "Checkout tests"]),
            (PhoneFact(.claude, .waits(nil), in: "/work/shop", titled: "12345"), 0, ["v": 1, "kind": "waits", "agent": "claude", "project": "shop"]),
            (PhoneFact(.claude, .waits(.question), in: "/work/shop", asking: "Which @one?"), 0, ["v": 1, "kind": "waits", "agent": "claude", "what": "question", "project": "shop", "question": "Which one?"]),
        ]
        for (fact, more, body) in facts {
            let server = try await SmallServer(200)
            try await PhoneRelay(at: server.address).send(PhoneMessage(fact, and: Self.others(more)), by: secret)
            #expect(event(server.asked[0]) == body)
        }
    }

    @Test(arguments: [
        (PhoneMessage(.build(in: "acme/shop-api"), and: [.build(in: nil), .build(in: nil)]), #"{"v":1,"kind":"build","project":"shop api","more":2,"rest":"builds"}"#),
        (PhoneMessage(.review(in: "acme/one-two-three-four"), and: [.review(in: nil)]), #"{"v":1,"kind":"review","more":1,"rest":"reviews"}"#),
        (PhoneMessage(.start(of: .codex, in: "~/shop"), and: [.build(in: nil), .review(in: nil)]), #"{"v":1,"kind":"start","agent":"codex","project":"shop","more":2,"rest":"others"}"#),
        (PhoneMessage(.start(of: nil, in: nil)), #"{"v":1,"kind":"start"}"#),
    ])
    func aBuildAReviewAndAStartAreTold(message: PhoneMessage, body: String) async throws {
        let server = try await SmallServer(200)
        try await PhoneRelay(at: server.address).send(message, by: secret)
        #expect(event(server.asked[0]) == event("\r\n\r\n" + body))
    }

    private func event(_ asked: String) -> NSDictionary? {
        (try? JSONSerialization.jsonObject(with: Data((asked.components(separatedBy: "\r\n\r\n").last ?? "").utf8))) as? NSDictionary
    }

    // MARK: What comes back

    private static let link = "https://t.me/invented_bot?start=abcdefghijklmnopqrst_-"

    @Test func aNewLinkIsTaken() async throws {
        let server = try await SmallServer(200, #"{"secret":"\#(Self.word)","url":"\#(Self.link)"}"#)
        #expect(try await PhoneRelay(at: server.address).offer() == PhoneOffer(secret: secret, address: URL(string: Self.link)!))
    }

    /// The link is opened on this Mac: nothing but a link to a bot with a code may come of an answer.
    @Test(arguments: [
        (429, "", .busy), (400, "", .refused), (503, "", .refused), (200, "", .refused), (200, "{}", .refused), (200, #"{"secret":"short","url":"\#(link)"}"#, .refused),
        (200, #"{"secret":"\#(word)","url":"https://evil.example/x?start=abc"}"#, .refused), (200, #"{"secret":"\#(word)","url":"file:///Applications/Calculator.app"}"#, .refused),
        (200, #"{"secret":"\#(word)","url":"https://t.me/bot?start=abc&x=1"}"#, .refused), (200, #"{"secret":"\#(word)","url":"http://t.me/bot?start=abc"}"#, .refused), (200, #"{"secret":"\#(word)","url":"https://t.me/bot"}"#, .refused),
        (201, #"{"secret":"\#(word)","url":"\#(link)"}"#, .refused),
    ] as [(Int, String, PhoneFailure)])
    func anyOtherAnswerToANewLinkIsAFailure(status: Int, body: String, expected: PhoneFailure) async throws {
        let server = try await SmallServer(status, body), relay = PhoneRelay(at: server.address)
        #expect(await failure { () async throws(PhoneFailure) in _ = try await relay.offer() } == expected)
        withExtendedLifetime(server) {}
    }

    @Test(arguments: [
        (200, #"{"state":"waiting"}"#, .waiting, nil), (200, #"{"state":"connected","name":"Anna"}"#, .connected(name: "Anna"), nil), (200, #"{"state":"connected"}"#, .connected(name: nil), nil),
        (401, "", nil, .notLinked), (200, #"{"state":"odd"}"#, nil, .refused), (200, #"{"state":"connected","name":7}"#, nil, .refused), (200, "<html>", nil, .refused), (503, "", nil, .refused), (404, "", nil, .refused), (204, "", nil, .refused), (201, #"{"state":"waiting"}"#, nil, .refused),
    ] as [(Int, String, PhoneState?, PhoneFailure?)])
    func theStateOfALink(status: Int, body: String, state: PhoneState?, expected: PhoneFailure?) async throws {
        let server = try await SmallServer(status, body), relay = PhoneRelay(at: server.address)
        var found: PhoneState?
        #expect(await failure { () async throws(PhoneFailure) in found = try await relay.state(of: secret) } == expected && found == state)
        withExtendedLifetime(server) {}
    }

    @Test func aNameIsNeverLong() async throws {
        let server = try await SmallServer(200, #"{"state":"connected","name":"\#(String(repeating: "a\u{301}", count: 500))"}"#)
        let state = try await PhoneRelay(at: server.address).state(of: secret)
        #expect(state == .connected(name: String(repeating: "a\u{301}", count: 32)))
        withExtendedLifetime(server) {}
    }

    @Test(arguments: [
        (200, "", nil), (401, "", .notLinked), (410, "", .blocked), (429, #"{"why":"soon"}"#, .soon), (429, #"{"why":"day"}"#, .day), (429, #"{"why":"busy"}"#, .busy), (429, #"{"why":"odd"}"#, .refused), (429, "", .refused),
        (400, "", .refused), (502, "", .refused), (503, "", .refused), (204, "", .refused), (500, "", .refused),
    ] as [(Int, String, PhoneFailure?)])
    func whatBecameOfAMessage(status: Int, body: String, expected: PhoneFailure?) async throws {
        let server = try await SmallServer(status, body), relay = PhoneRelay(at: server.address)
        #expect(await failure { () async throws(PhoneFailure) in try await relay.send(PhoneMessage(PhoneFact(.claude, .test)), by: secret) } == expected)
        #expect(server.asked.count == 1, "never a second time")
    }

    /// What Telegram has taken is not told as lost for what comes after the status.
    @Test(arguments: [SmallServer.End.never, .floods]) func anAnswerWithoutAnEndIsTheAnswer(end: SmallServer.End) async throws {
        let patience = end == .never ? 3.0 : 45
        let json = ["Content-Type": "application/json"] // else the system waits for more of it, to find out what it is
        let sent = try await SmallServer(200, " ", headers: json, end: end), relay = PhoneRelay(at: sent.address, patience: patience)
        #expect(await failure { () async throws(PhoneFailure) in try await relay.send(PhoneMessage(PhoneFact(.claude, .test)), by: secret) } == nil)
        let state = try await SmallServer(200, #"{"state":"waiting"}"#, headers: json, end: end)
        #expect(await failure { () async throws(PhoneFailure) in _ = try await PhoneRelay(at: state.address, patience: patience).state(of: secret) } == .refused)
        #expect(max(sent.given, state.given) < 16 << 20, "\(sent.given) and \(state.given) bytes")
    }

    @Test(arguments: [(4096, true), (4097, false)]) func anAnswerHasALimit(length: Int, counts: Bool) async throws {
        let server = try await SmallServer(200, #"{"state":"waiting"}"#.padding(toLength: length, withPad: " ", startingAt: 0)), relay = PhoneRelay(at: server.address)
        #expect(await failure { () async throws(PhoneFailure) in _ = try await relay.state(of: secret) } == (counts ? nil : .refused))
        withExtendedLifetime(server) {}
    }

    @Test(arguments: [(204, nil), (200, .refused), (503, .refused)] as [(Int, PhoneFailure?)])
    func aLinkIsRemoved(status: Int, expected: PhoneFailure?) async throws {
        let server = try await SmallServer(status), relay = PhoneRelay(at: server.address)
        #expect(await failure { () async throws(PhoneFailure) in try await relay.remove(secret) } == expected)
        withExtendedLifetime(server) {}
    }

    @Test(arguments: [301, 302, 303, 307, 308]) func nobodyIsFollowedElsewhere(status: Int) async throws {
        let elsewhere = try await SmallServer(200), server = try await SmallServer(status, headers: ["Location": "\(elsewhere.address)/phone/event"])
        let relay = PhoneRelay(at: server.address)
        #expect(await failure { () async throws(PhoneFailure) in try await relay.send(PhoneMessage(PhoneFact(.claude, .test)), by: secret) } == .refused)
        #expect(server.asked.count == 1 && elsewhere.asked == [], "the secret goes to nobody else")
    }

    @Test func withoutAnAnswerOrANetworkItIsUnreachable() async throws {
        let silent = try await SmallServer(nil), slow = PhoneRelay(at: silent.address, patience: 3)
        #expect(await failure { () async throws(PhoneFailure) in try await slow.send(PhoneMessage(PhoneFact(.claude, .test)), by: secret) } == .unreachable)
        #expect(silent.asked.count == 1, "never a second time")
        let nobody = PhoneRelay(at: URL(string: "http://127.0.0.1:1")!)
        #expect(await failure { () async throws(PhoneFailure) in try await nobody.send(PhoneMessage(PhoneFact(.claude, .test)), by: secret) } == .unreachable)
        let settings = PhoneRelay.settings(PhoneRelay.patience)
        #expect(settings.timeoutIntervalForRequest == 45 && settings.timeoutIntervalForResource == 45, "the relay itself may try for 44 s")
        #expect(!settings.httpShouldSetCookies && settings.urlCache == nil && settings.urlCredentialStorage == nil && !settings.waitsForConnectivity)
    }

    // MARK: The secret

    @Test func theSecretIsInNoDescription() {
        let link = KeptLink(secret: secret, name: "Anna"), offer = PhoneOffer(secret: secret, address: URL(string: "https://t.me/b?start=c")!)
        var dumped = ""
        dump(link, to: &dumped)
        dump(offer, to: &dumped)
        for text in ["\(secret)", String(reflecting: secret), "\(link)", "\(offer)", "\(Optional(secret) as Any)", dumped] { #expect(!text.contains(Self.word.prefix(8)), "\(text.count) signs") }
    }

    @Test(arguments: ["", "short", word + "a", word.dropLast() + "!", word.dropLast() + "\n", word.dropLast() + "é"])
    func whatTheRelayHasNotMadeIsNoSecret(text: String) { #expect(PhoneSecret(text) == nil) }
}
