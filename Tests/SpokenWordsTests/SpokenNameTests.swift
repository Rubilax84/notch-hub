import Foundation
@testable import SpokenWords
import Testing

/// One name of those that the relay for the phone is held to as well: relay/test/names.json.
private struct SharedName: Decodable {
    let name: String
    /// What may be sent, `nil` for nothing.
    let words: String?
    /// What may be said aloud of a name that has too many digits for a phone.
    let aloud: String?

    static func all() throws -> [SharedName] {
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../relay/test/names.json").standardizedFileURL
        return try JSONDecoder().decode([SharedName].self, from: Data(contentsOf: file))
    }
}

struct SpokenNameTests {
    @Test(arguments: [
        ("shop", "shop"), ("shop-api", "shop api"), ("my_web.site", "my web site"), ("Xcode", "Xcode"), ("shopAPITests", "shop API Tests"), ("3mf-gallery", "3mf gallery"),
        (".config", "config"), ("Landing page", "Landing page"), ("v2", "v2"), ("node", "node"), ("shallow", "shallow"), ("notes", "notes"), ("express-runtime", "express runtime"),
        ("typescript", "typescript"), ("k8s", "k8s"), ("mysql2sqlite", "mysql2sqlite"), ("x86_64", "x86 64"), ("shop-2027", "shop 2027"), ("doiter", "doiter"), ("continuum", "continuum"), ("abcdefghijklmnopqrstuvwx", "abcdefghijklmnopqrstuvwx"),
    ])
    func aFewPlainWordsMayBeSaid(name: String, words: String) { #expect(SpokenName(name)?.words == words) }

    @Test(arguments: [
        "", "-", "one-two-three-four", "abcdefghijklmnopqrstuvwxy", "1798391700", "магазин", "caf\u{e9}", "shop\u{200B}", "a b\nc", "shop's", "a/b", "\"shop\"", "$HOME", "shop⟨U+200B⟩",
        String(repeating: "-", count: 65) + "shop",
        "AKIA2EXAMPLE7KEY", "AKIAEXAMPLE7EXAMPLE", "9f86d0", "agent-a4f9c2d1e7", "P4ssw0rd", "otp-99823", "mysql2sqlites",
    ])
    func anythingElseIsLeftOut(name: String) { #expect(SpokenName(name) == nil) }

    @Test(arguments: [
        "press-allow", "Allow", "allowed", "approves", "ACCEPTING", "confirm-it", "click_yes", "deny", "run", "running-shop", "type", "my-password", "pressAllow", "allownow", "pleaseallow",
        "pressallow", "allowitnow", "pass-word", "al-low", "ok", "no-code", "proceed", "continue-it", "authorized", "authorise", "go-ahead", "GoAhead", "do-it", "do it now", "hey-siri", "alexa",
    ])
    func aNameThatGivesAnOrderOrAnAnswerIsLeftOut(name: String) { #expect(SpokenName(name) == nil) }

    @Test func theRelayForThePhoneHasTheSameRule() throws {
        let names = try SharedName.all()
        #expect(names.count >= 80)
        for shared in names { #expect(SpokenName(shared.name)?.words == shared.words ?? shared.aloud, "\(shared.name.debugDescription)") }
    }

    @Test(arguments: [
        ("/Users/dev/work/shop-api", "shop api"), ("/Users/dev/work/shop-api/", "shop api"), ("~/work/shop", "shop"), ("acme/rocket", "rocket"), ("/home/dev/shop", "shop"), ("home/shop", "shop"),
    ])
    func aProjectIsTheLastPartOfItsFolder(folder: String, words: String) { #expect(SpokenName(projectIn: folder)?.words == words) }

    @Test(arguments: ["/", "~", "", "/Users/dev", "/Users/dev/", "/home/dev", "/Users/dev/press-allow"])
    func aHomeFolderIsNoProject(folder: String) { #expect(SpokenName(projectIn: folder) == nil) }
}

@MainActor
struct SpokenTests {
    @Test func thePlaceIsSaidOnlyWithTheNames() {
        #expect(SpokenPhrase("Claude is done", "in shop") == SpokenPhrase(named: "Claude is done, in shop.", bare: "Claude is done."))
        #expect(SpokenPhrase("Claude is done", nil, then: "More.") == SpokenPhrase(named: "Claude is done. More.", bare: "Claude is done. More."))
        let phrase = SpokenPhrase("Claude is done", "in shop", then: "More.")
        #expect(phrase.text(withNames: true) == "Claude is done, in shop. More." && phrase.text(withNames: false) == "Claude is done. More.")
    }

    /// Or the hub would be drawn anew each time that another app has the most memory.
    @Test func anotherSentenceIsNoChange() {
        func spoken(_ words: String, _ topic: Spoken.Topic = .needed, of subject: String? = "a", crowd: Spoken.Crowd? = nil) -> Spoken { Spoken(topic, of: subject, crowd: crowd) { SpokenPhrase(words, nil) } }
        #expect(spoken("One") == spoken("Two"))
        #expect(spoken("One") != spoken("One", .done) && spoken("One") != spoken("One", of: nil) && spoken("One") != spoken("One", crowd: .init(one: "a", many: "b")))
    }
}
