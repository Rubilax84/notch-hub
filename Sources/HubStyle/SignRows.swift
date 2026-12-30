import AppKit
import Synchronization

/// A text laid out in rows, with nothing left out: where a line of it begins and where one only goes on is known of each row.
public final class SignRows: Sendable {
    struct Row: Equatable, Sendable {
        /// Of all signs.
        let signs: Range<Int>
        /// The number of the line that begins here, `nil` where one goes on.
        let line: Int?
        let top: CGFloat
        let height: CGFloat
        /// Below `top`.
        let baseline: CGFloat
    }

    struct Page: Equatable, Sendable {
        var rows: [Row] = []
        /// The room at the left for the numbers, and for the sign of a line that goes on. No text ever stands there.
        var margin: CGFloat = 0
        var width: CGFloat = 0
        var height: CGFloat { rows.last.map { $0.top + $0.height } ?? 0 }
    }

    /// So many places without a gap are never broken; a longer run may be anywhere.
    static let longestWhole: CGFloat = 20
    static let pieceRows = 200
    /// Any sign has room in the narrowest row.
    static let fewestPlaces = SignSet.mostPlaces

    nonisolated(unsafe) let font: NSFont // fonts never change
    nonisolated(unsafe) let numbers: NSFont
    let signs: [Sign]
    private let lines: [Range<Int>]
    /// The width of a plain sign.
    private let place: CGFloat
    /// The last few widths asked for: a layout asks several times for the same.
    private let pages = Mutex<[(width: CGFloat, page: Page)]>([])
    private let shown = Mutex(Page())

    public init(_ text: String, size: CGFloat) {
        let set = SignSet(size: size)
        var signs: [Sign] = [], lines: [Range<Int>] = []
        numbers = .monospacedDigitSystemFont(ofSize: size - 2, weight: .regular)
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let start = signs.count
            signs += set.signs(of: line)
            lines.append(start..<signs.count)
        }
        (font, place) = (set.font, set.place)
        (self.signs, self.lines) = (signs, lines)
        places = signs.reduce(0) { $0 + ($1.kind == .tab ? CGFloat(SignSet.tabPlaces) : $1.width / set.place) }
        pieces = (lines.count + Int(places / (Self.longestWhole - 1))) / Self.pieceRows + 1
    }

    /// The width of all of it in plain signs.
    public let places: CGFloat

    var hasSeveralLines: Bool { lines.count > 1 }

    /// The rows are drawn in so many pieces. How many rows there are is known with the width only, so this is for the most there can be
    /// at twice `longestWhole`, where a row that is broken is at least half full. A piece too many stays empty.
    let pieces: Int

    /// The last one has all that is left, in a narrower place as well.
    func piece(_ index: Int, of page: Page) -> Range<Int> {
        let count = page.rows.count, start = min(index * Self.pieceRows, count)
        return start..<(index == pieces - 1 ? count : min(start + Self.pieceRows, count))
    }

    /// `width` is `nil` when there is room without end.
    func page(for width: CGFloat?) -> Page {
        let width = max(width ?? .infinity, Self.fewestPlaces * place)
        if let known = pages.withLock({ $0.first { $0.width == width } }) { return known.page }
        // One line alone needs no margin until it goes on in a second row.
        var page = hasSeveralLines ? Page() : layOut(in: width, margin: 0)
        if hasSeveralLines || page.rows.count > 1 { page = layOut(in: width, margin: margin) }
        pages.withLock { [page] in $0 = $0.suffix(3) + [(width, page)] }
        return page
    }

    /// What has been given its place on the screen is what is drawn there: laid out again in a room rounded to whole points,
    /// a text could have a row more than there is place for.
    var placed: Page {
        get { shown.withLock { $0 } }
        set { shown.withLock { $0 = newValue } }
    }

    private var margin: CGFloat { CGFloat(String(lines.count).count) * numbers.pointSize * 0.65 + 9 }

    private func layOut(in width: CGFloat, margin: CGFloat) -> Page {
        var page = Page(margin: margin), top: CGFloat = 0
        let ascent = font.ascender, descent = -font.descender
        for (index, line) in lines.enumerated() {
            for (part, range) in broken(line, at: max(width - margin, Self.fewestPlaces * place)).enumerated() {
                // A tall sign makes its row taller and reaches into no other.
                let above = max(ascent, signs[range].lazy.map(\.ascent).max() ?? 0), below = max(descent, signs[range].lazy.map(\.descent).max() ?? 0)
                let height = (above + below).rounded(.up) + 1
                page.rows.append(Row(signs: range, line: part == 0 ? index + 1 : nil, top: top, height: height, baseline: above.rounded(.up)))
                page.width = max(page.width, (margin + self.width(of: range)).rounded(.up))
                top += height
            }
        }
        return page
    }

    /// After a gap where there is one near enough, or else after a slash, or else where the room ends.
    private func broken(_ line: Range<Int>, at width: CGFloat) -> [Range<Int>] {
        var rows: [Range<Int>] = [], start = line.lowerBound, index = start, x: CGFloat = 0
        var gap: (after: Int, x: CGFloat)?, slash = gap
        while index < line.upperBound {
            let next = x + self.width(of: signs[index], at: x)
            if next > width + 0.01, index > start {
                let end = [gap, slash].lazy.compactMap(\.self).first { x - $0.x <= Self.longestWhole * self.place }?.after ?? index
                rows.append(start..<end)
                (start, index, x, gap, slash) = (end, end, 0, nil, nil)
                continue
            }
            x = next
            index += 1
            switch signs[index - 1].kind {
            case .space, .tab: gap = (index, x)
            case .plain where signs[index - 1].text == "/": slash = (index, x)
            case .plain, .other: break
            }
        }
        return rows + [start..<line.upperBound]
    }

    func width(of sign: Sign, at x: CGFloat) -> CGFloat {
        guard sign.kind == .tab else { return sign.width }
        let stop = CGFloat(SignSet.tabPlaces) * place
        return ((x / stop + 0.01).rounded(.down) + 1) * stop - x
    }

    private func width(of range: Range<Int>) -> CGFloat { signs[range].reduce(0) { $0 + width(of: $1, at: $0) } }
}
