@testable import AgentsFeature
import AppKit
import Core
@testable import HubStyle
import SwiftUI
import Testing
import TestSupport
import VisibleText

/// The text of a card as the eye has it: what differs looks different, and all stands where it belongs.
@MainActor @Suite(.serialized)
struct CardTextTests {
    /// Light and dark of a drawn view, row by row from its top.
    struct Drawing: Equatable {
        let width: Int
        let rows: [[UInt8]]

        func part(rows range: Range<Int>, columns: Range<Int>) -> [[UInt8]] { rows[range].map { Array($0[columns]) } }
        /// From one line of text to the next: the rows in which there is something, taken together.
        var lines: [Range<Int>] {
            var found: [Range<Int>] = [], start: Int?
            for (index, row) in rows.enumerated() {
                let isEmpty = row.allSatisfy { $0 <= 60 }
                if !isEmpty, start == nil { start = index }
                if isEmpty, let begun = start { found.append(begun..<index); start = nil }
            }
            return found + (start.map { [$0..<rows.count] } ?? [])
        }
    }

    static func draw(_ view: some View, width: CGFloat = 384, height: CGFloat = 160) throws -> Drawing {
        let host = NSHostingView(rootView: view.frame(width: width, height: height, alignment: .topLeading).background(.black).environment(\.colorScheme, .dark))
        host.frame = CGRect(x: 0, y: 0, width: width, height: height)
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let image = try #require(bitmap.cgImage), size = (image.width, image.height)
        var bytes = [UInt8](repeating: 0, count: size.0 * size.1)
        let context = try #require(CGContext(data: &bytes, width: size.0, height: size.1, bitsPerComponent: 8, bytesPerRow: size.0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0))
        context.draw(image, in: CGRect(x: 0, y: 0, width: size.0, height: size.1))
        context.flush()
        return Drawing(width: size.0, rows: (0..<size.1).map { Array(bytes[$0 * size.0..<($0 + 1) * size.0]) })
    }

    /// The box of a card with this command in it.
    private func box(_ text: String) throws -> Drawing {
        try Self.draw(RequestText(parts: [.init(label: "command", text: text)]) {}, width: 432)
    }

    /// A comment runs nothing, and what stands on a line of its own behind it does.
    @Test(arguments: ["rm -rf ~/work", "~/.local/bin/deploy --now", "  rm -rf ~/work"])
    func aLineBreakDoesNotLookLikeAWrap(command: String) throws {
        for length in 36...60 {
            let comment = "# " + String(repeating: "abc ", count: 20).prefix(length - 3) + "x"
            #expect(try box(comment + " " + command) != box(comment + "\n" + command), "the same picture after \(length) characters")
        }
    }

    @Test(arguments: ["\u{5D0}", "\u{5D0}\u{5D1}\u{5D2}", "\u{634}\u{628}", "\u{661}\u{662}", "\u{10D0A}"])
    func lettersFromTheRightKeepTheirPlace(word: String) throws {
        let beginning = try box("cat \(word)"), whole = try box("cat \(word) > \u{5D3} (b)")
        let line = try #require(beginning.lines.last)
        // All up to the last letter of the first word is where it was without the rest.
        let end = try #require((0..<beginning.width - 30).last { column in beginning.rows[line].contains { $0[column] > 60 } })
        #expect(beginning.part(rows: line, columns: 24..<end) == whole.part(rows: line, columns: 24..<end))
        // Nor does it matter what stands right beside them.
        let close = try box("cat \(word)>\u{5D3}(b)")
        #expect(beginning.part(rows: line, columns: 24..<end) == close.part(rows: line, columns: 24..<end))
    }

    /// A number where a line begins, when there are several, and an arrow where one goes on: each row has the one or the other.
    @Test func everyRowHasItsMark() throws {
        let text = "one\n" + String(repeating: "word ", count: 25) + "\n\nlast", page = SignRows(text, size: 12).page(for: 384)
        let marks = try Self.draw(ExactText(text, size: 12)), scale = CGFloat(marks.width) / 384
        let alone = String(repeating: "word ", count: 12), single = SignRows(alone, size: 12).page(for: 384), drawn = try Self.draw(ExactText(alone, size: 12))
        #expect(page.rows.map { $0.line != nil } == [true, true, false, false, true, true] && single.rows.count == 2)
        func hasMark(_ row: SignRows.Row, _ drawing: Drawing, _ margin: CGFloat) -> Bool {
            drawing.rows[Int(row.top * scale)..<Int((row.top + row.height) * scale)].contains { $0[0..<Int((margin - 3) * scale)].contains { $0 > 60 } }
        }
        #expect(page.rows.allSatisfy { hasMark($0, marks, page.margin) })
        #expect(single.rows.map { hasMark($0, drawn, single.margin) } == [false, true], "one line alone needs no number")
    }

    @Test func aTallSignIsNotDrawnOverTheLinesBesideIt() throws {
        let plain = try box("echo hello\nX\nrm -rf ~/work"), tall = try box("echo hello\n\u{12031}\u{12031}\nrm -rf ~/work")
        let first = plain.lines[1], last = try #require(plain.lines.last), columns = 24..<plain.width - 24
        #expect(plain.part(rows: first, columns: columns) == tall.part(rows: first, columns: columns))
        #expect(plain.part(rows: last, columns: columns) == tall.part(rows: try #require(tall.lines.last), columns: columns))
    }

    /// Hieroglyphs that fonts have no picture for, and one that no font here knows: both are named.
    @Test(arguments: ["\u{133FA}", "\u{13404}", "\u{528}", "\u{FFFC}"])
    func whatHasNoPictureIsNamed(sign: String) throws {
        #expect(try box("ls ~/\(sign)work").rows != box("ls ~/ work").rows)
        let wide = try box("ls ~/\(sign)work"), plain = try box("ls ~/work")
        func right(_ drawing: Drawing) throws -> Int {
            let line = drawing.rows[try #require(drawing.lines.last)]
            return (0..<drawing.width - 30).last { column in line.contains { $0[column] > 60 } } ?? 0
        }
        #expect(try right(wide) > right(plain) + 80)
    }

    /// The end of a line is where nobody looks for a space, and behind a backslash it decides what runs.
    @Test func aSpaceAtTheEndOfALineIsSeen() throws {
        #expect(try box("echo a \\\nrm -rf b") != box("echo a \\ \nrm -rf b"))
        let long = "/work/" + String(repeating: "abcdefgh", count: 9)
        let differing = try (48...58).filter { try box("rm -rf " + long.prefix($0 - 7) + "xy") == box("rm -rf " + long.prefix($0 - 7) + " xy") }
        #expect(differing.isEmpty, "a space where the line wraps is not seen after \(differing)")
    }
}

/// How a text is laid out: every sign once, in its order, and each row with its mark.
struct SignRowsTests {
    private let place = SignSet(size: 12).place

    /// Each row as its mark and its text.
    private func rows(_ text: String, places: CGFloat, margin: Bool = true) -> [String] {
        let rows = SignRows(text, size: 12), page = rows.page(for: places * place + (margin ? rows.page(for: 1).margin : 0))
        return page.rows.map { row in (row.line.map(String.init) ?? "+") + "|" + rows.signs[row.signs].map(\.text).joined() }
    }

    @Test func aLineHasANumberAndARowThatGoesOnHasNone() {
        #expect(rows("one two three\nfour", places: 8) == ["1|one two ", "+|three", "2|four"])
        #expect(rows("one two three", places: 13, margin: false) == ["1|one two three"])
        #expect(rows("one two three", places: 12, margin: false) == ["1|one two ", "+|three"])
        #expect(rows("", places: 9) == ["1|"] && rows("\n\n", places: 9) == ["1|", "2|", "3|"])
        #expect(rows("one twos \n", places: 8) == ["1|one ", "+|twos ", "2|"], "a space that does not fit takes its word along")
    }

    /// Up to twenty places a word is not broken where it can be helped.
    @Test func onlyALongRunIsBroken() {
        let twenty = String(repeating: "a", count: 20)
        #expect(rows("xyz \(twenty)\n", places: 23) == ["1|xyz ", "+|\(twenty)", "2|"])
        #expect(rows("xyz \(twenty)bcd\n", places: 25) == ["1|xyz \(twenty)b", "+|cd", "2|"])
        #expect(rows("abcdefghij\n", places: 9) == ["1|abcdefghi", "+|j", "2|"])
        #expect(rows(String(repeating: " ", count: 20), places: 9).map(\.count) == [11, 11, 4], "spaces take their room as any other")
    }

    @Test func aLongPathIsBrokenAfterASlash() {
        let long = String(repeating: "a", count: 25)
        #expect(rows("rm \(long)/bcd/efg\n", places: 35) == ["1|rm \(long)/bcd/", "+|efg", "2|"])
        #expect(rows("\(long)/b cd/efgh\n", places: 32) == ["1|\(long)/b ", "+|cd/efgh", "2|"], "a gap goes first")
        #expect(rows("a/\(long)\n", places: 24) == ["1|a/\(long.dropLast(3))", "+|aaa", "2|"], "one too far back is of no use")
    }

    @Test func aTabLeadsToTheNextStop() {
        let rows = SignRows("ab\tc\t\td", size: 12), page = rows.page(for: nil)
        #expect(abs(page.width - 25 * place) < 1.01 && page.margin == 0)
    }

    @Test func thereIsAMarginOnlyWithMoreThanOneRow() {
        let one = SignRows("one two three", size: 12)
        #expect(one.page(for: nil).margin == 0 && one.page(for: 13 * place).margin == 0 && one.page(for: 12 * place).margin > 0)
        #expect(SignRows("a\nb", size: 12).page(for: nil).margin > 0)
        #expect(SignRows(String(repeating: "\n", count: 9999), size: 12).page(for: nil).margin > SignRows("a\nb", size: 12).page(for: nil).margin + 15)
    }

    /// Nothing is left out, twice there or in another order, in whatever width, and the pieces have all rows between them.
    @Test(arguments: ["", "\n", "ls -la ~/work", "a  \n\t\tb \t c\n", String(repeating: "/very/long", count: 30), String(repeating: "word ", count: 900), String(repeating: "\n", count: 700),
                      String(repeating: "世", count: 3000), String(repeating: "\t", count: 2000), "cp \u{5D0} \u{5D1} e\u{301} 🙂 \u{FDFD}" + String(repeating: "\u{12031}", count: 60)])
    func everySignHasItsPlaceOnce(text: String) {
        for width in [1, 60, 200, 297, 408, 2000] as [CGFloat?] + [nil] {
            let rows = SignRows(text, size: 12), page = rows.page(for: width)
            var drawn = "", end = 0, bottom: CGFloat = 0, lines = 0
            for row in page.rows {
                #expect(row.signs.lowerBound == end && row.top == bottom && row.height >= 15 && row.baseline < row.height)
                (end, bottom) = (row.signs.upperBound, row.top + row.height)
                if let line = row.line { lines += 1; #expect(line == lines); if line > 1 { drawn += "\n" } }
                drawn += rows.signs[row.signs].map(\.text).joined()
            }
            #expect(drawn.unicodeScalars.elementsEqual(text.unicodeScalars) && end == rows.signs.count && bottom == page.height)
            let pieces = (0..<rows.pieces).map { rows.piece($0, of: page) }
            #expect(pieces.flatMap(Array.init) == Array(page.rows.indices))
            if width ?? 400 >= 297 { #expect(pieces.allSatisfy { $0.count <= SignRows.pieceRows }) }
        }
    }

    /// Letters of some languages, and tones of an emoji, go together without end into what counts as one character.
    /// Wider than a row, it would run out of the box to the right, where nobody sees the rest of it.
    @Test(.timeLimit(.minutes(1)), arguments: [
        ("\u{1100}", 20_000), ("\u{1100}", 6), ("\u{915}\u{94D}", 10_000), ("🏽", 16_000), ("a\u{FF9E}", 10_000), ("\u{FF9E}", 20_000), ("\u{1F1FA}", 16_000), ("\u{12219}", 2),
    ] as [(String, Int)])
    func noSignIsWiderThanARow(part: String, count: Int) {
        let text = String(repeating: part, count: count)
        let rows = SignRows(text.visible, size: 12)
        #expect(rows.signs.allSatisfy { $0.width <= SignRows.fewestPlaces * place && $0.ascent + $0.descent < 60 })
        for width in [100, 408] as [CGFloat] { #expect(rows.page(for: width).width <= width + 1) }
        #expect(rows.signs.count > 1)
    }

    /// Its picture is all inside its own room, so that it covers nothing beside it.
    @Test(arguments: ["\u{FDFD}", "\u{12031}", "e\u{302}\u{301}", "j", "🙂", "\u{5D0}\u{5B8}", "\u{915}\u{93F}"])
    func aSignKeepsToItsRoom(text: String) throws {
        let set = SignSet(size: 12), sign = try #require(set.signs(of: text[...]).first)
        let ink = CTLineGetBoundsWithOptions(SignSet.line(text, set.font), .useGlyphPathBounds)
        let page = SignRows(text, size: 12).page(for: nil), row = page.rows[0]
        if sign.kind == .other { #expect(ink.minX + sign.shift >= 0 && ink.maxX + sign.shift <= sign.width) }
        #expect(ink.maxY <= row.baseline && -ink.minY <= row.height - row.baseline)
    }

    /// All there are, a part at a time: none is left that draws nothing, or the box of a missing picture, without being named.
    @Test(arguments: 0..<18)
    func everyCharacterIsSeen(part: UInt32) {
        let set = SignSet(size: 12)
        var unseen: [String] = []
        // From one plane of Unicode to the next, the crowded first one in two.
        let plane = max(part, 1) - 1, start = part == 1 ? 0x8000 : plane << 16, end = part == 0 ? 0x8000 : (plane + 1) << 16
        for scalar in (start..<end).lazy.compactMap(Unicode.Scalar.init) where scalar.value > 0x20 && ![.unassigned, .privateUse].contains(scalar.properties.generalCategory) {
            for sign in set.signs(of: String(scalar).visible[...]) {
                let ink = CTLineGetBoundsWithOptions(SignSet.line(sign.text, set.font), .useGlyphPathBounds)
                if ink.width <= 0.3 || ink.height <= 0.3 { unseen.append(scalar.spelled) }
            }
        }
        #expect(unseen.isEmpty)
    }
}
