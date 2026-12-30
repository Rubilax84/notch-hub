import AppKit
import CoreText
import VisibleText

/// What stands for one character on the screen, or for a part of one that is too wide. It is drawn by itself, so that no other can move, turn, join or cover it.
struct Sign: Sendable {
    enum Kind: Sendable { case plain, other, space, tab }

    let text: String
    let kind: Kind
    /// The room it takes, all of its picture included.
    let width: CGFloat
    /// How far from the left of its room it begins.
    var shift: CGFloat = 0
    var ascent: CGFloat = 0
    var descent: CGFloat = 0
}

/// The signs of one font of digits and letters of the same width.
final class SignSet {
    /// A tab leads to the next multiple of so many places, as in a terminal.
    static let tabPlaces = 8
    /// What counts as one character may go on without end in some languages, and would run out of any row.
    static let mostPlaces: CGFloat = 8

    let font: NSFont
    /// Of every plain character.
    let place: CGFloat
    private var plain: [Sign] = []
    private var others: [Character: [Sign]] = [:]

    init(size: CGFloat) {
        font = .monospacedSystemFont(ofSize: size, weight: .regular)
        place = CTLineGetTypographicBounds(Self.line("0", font), nil, nil, nil)
        plain = (0..<128).map { (code: UInt8) in
            Sign(text: String(Unicode.Scalar(code)), kind: code == 0x20 ? .space : code == 0x09 ? .tab : .plain, width: place)
        }
    }

    /// In the order in which they are stored, whatever language they are of.
    func signs(of text: Substring) -> [Sign] {
        var signs: [Sign] = []
        signs.reserveCapacity(text.utf8.count)
        for character in text {
            if let code = character.utf8.first, code < 128, character.utf8.count == 1 {
                signs.append(plain[Int(code)])
            } else {
                signs += pictures(of: character)
            }
        }
        return signs
    }

    private func pictures(of character: Character) -> [Sign] {
        if let known = others[character] { return known }
        let scalars = character.unicodeScalars
        let signs = picture(of: String(character)).map { [$0] } ?? (scalars.count == 1 ? spelled(scalars.first!) : scalars.flatMap { pictures(of: Character($0)) })
        others[character] = signs
        return signs
    }

    /// What this Mac has no picture of would be a gap, or a box as for any other.
    private func spelled(_ scalar: Unicode.Scalar) -> [Sign] {
        scalar.spelled.map { picture(of: String($0)) ?? Sign(text: String($0), kind: .other, width: place) }
    }

    /// `nil` when nothing would be seen, or only the box that stands for a missing picture, or when it would be too wide.
    private func picture(of text: String) -> Sign? {
        let line = Self.line(text, font)
        let hasFont = (CTLineGetGlyphRuns(line) as? [CTRun] ?? []).allSatisfy { run in
            guard let font = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] else { return false }
            return !(CTFontCopyPostScriptName(font as! CTFont) as String).contains("LastResort")
        }
        let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        guard hasFont, ink.width > 0.3, ink.height > 0.3 else { return nil }
        let shift = max(0, -ink.minX), width = max(CTLineGetTypographicBounds(line, nil, nil, nil), ink.maxX) + shift
        guard width <= Self.mostPlaces * place else { return nil }
        return Sign(text: text, kind: .other, width: width, shift: shift, ascent: ink.maxY, descent: -ink.minY)
    }

    /// Drawn in the colour of the context.
    static func line(_ text: String, _ font: NSFont) -> CTLine {
        CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            .font: font, NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ]))
    }
}
