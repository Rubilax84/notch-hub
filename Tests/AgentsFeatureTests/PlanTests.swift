@testable import AgentsFeature
import Testing

struct PlanLineTests {
    private typealias Piece = PlanLine.Piece
    private func line(_ text: String) throws -> PlanLine {
        let lines = PlanLine.all(of: text)
        try #require(lines.count == 1)
        return lines[0]
    }

    @Test(arguments: [
        ("# Plan", .heading(1)), ("###### a", .heading(6)), ("  ## a", .heading(2)), ("#", .heading(1)), ("####### a", .text), ("#a", .text), ("a # b", .text),
        ("- a", .item("-")), ("* a", .item("*")), ("+ a", .item("+")), ("1. a", .item("1.")), ("12) a", .item("12)")), ("\t- a", .item("-")), ("- ", .item("-")), ("999999999. a", .item("999999999.")),
        ("-a", .text), ("-", .text), ("--- ", .text), ("1.a", .text), ("1.", .text), ("1 a", .text), ("1- a", .text), (". a", .text), ("1234567890. a", .text), ("١. a", .text), ("**a** b", .text),
        ("a", .text), ("", .text), ("   ", .text), ("> a", .text), ("| a | b |", .text), ("```", .code), ("```swift", .code), ("  ````", .code), ("``a", .text), ("```a``` b", .text), ("~~~", .text),
    ] as [(String, PlanLine.Kind)])
    func knowsALineByItsMark(text: String, kind: PlanLine.Kind) throws {
        #expect(try line(text).kind == kind && line(text).written == text)
    }

    @Test(arguments: [
        ("a `b` c", [Piece(text: "a ", look: .plain), Piece(text: "`", look: .mark), Piece(text: "b", look: .code), Piece(text: "`", look: .mark), Piece(text: " c", look: .plain)]),
        ("**b**", [Piece(text: "**", look: .mark), Piece(text: "b", look: .strong), Piece(text: "**", look: .mark)]),
        ("`a ** b` ** c", [Piece(text: "`", look: .mark), Piece(text: "a ** b", look: .code), Piece(text: "`", look: .mark), Piece(text: " ** c", look: .plain)]),
        ("# a", [Piece(text: "#", look: .mark), Piece(text: " a", look: .plain)]), ("- a", [Piece(text: "a", look: .plain)]),
        ("[a](https://b.c)", [Piece(text: "[a](https://b.c)", look: .plain)]), ("<b>*a*</b>", [Piece(text: "<b>*a*</b>", look: .plain)]),
        ("a ` b", [Piece(text: "a ` b", look: .plain)]), ("a ** b", [Piece(text: "a ** b", look: .plain)]), ("2 ** 3 ** 4", [Piece(text: "2 ** 3 ** 4", look: .plain)]), ("**a **", [Piece(text: "**a **", look: .plain)]), ("** a**", [Piece(text: "** a**", look: .plain)]),
        ("****", [Piece(text: "****", look: .plain)]), ("   ", [Piece(text: "   ", look: .plain)]), ("", []),
        ("``a``", [Piece(text: "`", look: .plain), Piece(text: "`", look: .mark), Piece(text: "a", look: .code), Piece(text: "`", look: .mark), Piece(text: "`", look: .plain)]),
    ] as [(String, [PlanLine.Piece])])
    func marksCodeAndStrongWords(text: String, pieces: [PlanLine.Piece]) throws { #expect(try line(text).pieces == pieces) }

    /// Nothing in it is a heading or a list, and only as many backticks as began it end it.
    @Test func aFencedBlockIsCode() {
        let lines = PlanLine.all(of: "a\n````sh\n# no\n```\n- `x`\n```` no\n````\n# yes\n```\nopen")
        #expect(lines.map(\.kind) == [.text] + Array(repeating: .code, count: 6) + [.heading(1), .code, .code])
        #expect(lines.map { $0.pieces.map(\.look) } == [[.plain], [.mark], [.code], [.code], [.code], [.code], [.mark], [.mark, .plain], [.mark], [.code]])
    }

    /// Of signs that mean something, in every order.
    @Test func noCharacterIsEverLost() {
        var random = SystemRandomNumberGenerator()
        let signs = ["#", " ", "-", "*", "**", "`", "```", "\n", "\t", "1", ".", "a", "⚠️", "ш", "\n\n", "[", "](", "א"]
        for _ in 0..<3000 {
            let text = (0..<Int.random(in: 0...24, using: &random)).map { _ in signs.randomElement(using: &random)! }.joined()
            let written = PlanLine.all(of: text).map(\.written).joined(separator: "\n")
            #expect(written.unicodeScalars.elementsEqual(text.unicodeScalars), "\(text.debugDescription)")
        }
    }

    /// 64 KB of beginnings without an end, and of pairs, on one line.
    @Test(arguments: ["`", "**", "** a", "**a ", "`a` ", "a`` "])
    func aLongLineTakesNoTime(sign: String) {
        let text = String(repeating: sign, count: 65_000 / sign.utf8.count), start = ContinuousClock.now
        #expect(PlanLine.all(of: text).first?.written == text)
        let took = start.duration(to: .now)
        print("LONGEST line \(sign): \(took)")
        #expect(took < .milliseconds(1000))
    }
}

struct PlanTextTests {
    @Test func emptyLinesAreCountedAndThoseAtTheEndLeftOut() throws {
        let rows = try #require(PlanText.rows(of: "\na\n\n\n\n\nb\nc\n\n"))
        #expect(rows.map { if case .empty(let count) = $0 { count } else { 0 } } == [1, 0, 4, 0, 0])
        #expect(try #require(PlanText.rows(of: "a\n  ")).count == 2, "spaces are shown")
        #expect(try #require(PlanText.rows(of: "a" + String(repeating: "\n", count: 65_000) + "b")).count == 3)
    }

    @Test func aPlanOfTooManyLinesIsDrawnAsACommand() {
        let line = "a\n"
        #expect(PlanText.rows(of: String(repeating: line, count: PlanText.mostRows))?.count == PlanText.mostRows)
        #expect(PlanText.rows(of: String(repeating: line, count: PlanText.mostRows + 1)) == nil)
    }

    @Test(arguments: [("- a\tb", true), ("Шаг — ⚠️", true), ("שרת `a`", true), ("`שרת`", false), ("```\n\u{634}", false), ("\u{12031}", false), (String(repeating: "x", count: ProseText.longest + 1), false)])
    func onlyWhatTextShowsAsItIsIsSetByIt(text: String, isShown: Bool) throws {
        #expect(PlanWords.isShownByText(try #require(PlanLine.all(of: text).last)) == isShown)
    }
}
