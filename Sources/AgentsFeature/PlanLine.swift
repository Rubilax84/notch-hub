/// One line of a plan and what its marks make of it. A plan is Markdown, of which only the little is known that helps reading; all else is
/// plain text. No character is ever dropped: `written` gives the line back.
struct PlanLine: Equatable {
    enum Kind: Equatable {
        case text
        /// By the number of its `#`.
        case heading(Int)
        /// By its dash or number.
        case item(String)
        /// In a fenced block, or the fence itself.
        case code
    }

    struct Piece: Equatable {
        enum Look: Equatable { case plain, strong, code, mark }
        let text: String
        let look: Look
    }

    let kind: Kind
    /// The spaces and tabs before it. Those of code are a part of the code.
    let indent: String
    let pieces: [Piece]

    var words: String { pieces.map(\.text).joined() }
    var written: String { if case .item(let mark) = kind { "\(indent)\(mark) \(words)" } else { indent + words } }

    static func all(of text: String) -> [PlanLine] {
        var fence: Int?
        return text.split(separator: "\n", omittingEmptySubsequences: false).map { line in
            let ticks = fenceLength(line)
            if let open = fence {
                let isEnd = ticks.map { $0 >= open && line.allSatisfy { $0 == "`" || $0 == " " } } ?? false
                if isEnd { fence = nil }
                return PlanLine(kind: .code, pieces: piece(line, isEnd ? .mark : .code))
            }
            guard let ticks else { return PlanLine(line) }
            fence = ticks
            return PlanLine(kind: .code, pieces: piece(line, .mark))
        }
    }

    /// How many backticks begin a fence, `nil` for any other line: one with more of them behind is code within a text.
    private static func fenceLength(_ line: Substring) -> Int? {
        let rest = line.drop { $0 == " " }, ticks = rest.prefix { $0 == "`" }.count
        return ticks >= 3 && !rest.dropFirst(ticks).contains("`") ? ticks : nil
    }

    private init(kind: Kind, indent: Substring = "", pieces: [Piece]) {
        self.kind = kind
        self.indent = String(indent)
        self.pieces = pieces
    }

    /// One outside a fenced block.
    private init(_ line: Substring) {
        let rest = line.drop { $0 == " " || $0 == "\t" }, indent = line[..<rest.startIndex]
        let hashes = rest.prefix { $0 == "#" }, behind = rest[hashes.endIndex...]
        if rest.isEmpty {
            self.init(kind: .text, pieces: Self.piece(line, .plain))
        } else if (1...6).contains(hashes.count), behind.isEmpty || behind.first == " " {
            self.init(kind: .heading(hashes.count), indent: indent, pieces: Self.piece(hashes, .mark) + Self.pieces(of: behind))
        } else if let mark = Self.itemMark(rest) {
            self.init(kind: .item(String(mark)), indent: indent, pieces: Self.pieces(of: rest[mark.endIndex...].dropFirst()))
        } else {
            self.init(kind: .text, indent: indent, pieces: Self.pieces(of: rest))
        }
    }

    /// A dash, or a number with a dot or a bracket, before a space.
    private static func itemMark(_ line: Substring) -> Substring? {
        let digits = line.prefix { $0.isASCII && $0.isNumber }
        guard digits.count < 10, let next = line[digits.endIndex...].first, (digits.isEmpty ? "-*+" : ".)").contains(next) else { return nil }
        let mark = line.prefix(digits.count + 1)
        return line[mark.endIndex...].first == " " ? mark : nil
    }

    /// Code between backticks and strong words between pairs of stars, where both ends are there.
    private static func pieces(of text: Substring) -> [Piece] {
        var pieces: [Piece] = [], plain = text.startIndex, place = text.startIndex
        // Once looked for in vain, an end is not looked for again: a line of nothing but beginnings would take ever longer.
        var missing: Set<String> = []
        while place < text.endIndex {
            let mark = text[place] == "`" ? "`" : text[place...].hasPrefix("**") ? "**" : ""
            guard !mark.isEmpty, !missing.contains(mark) else { place = text.index(after: place); continue }
            let start = text.index(place, offsetBy: mark.count)
            guard let end = text[start...].firstRange(of: mark) else { missing.insert(mark); place = start; continue }
            let inner = text[start..<end.lowerBound]
            guard let first = inner.first, mark == "`" || first != " " && inner.last != " " else { place = start; continue }
            pieces += piece(text[plain..<place], .plain) + piece(text[place..<start], .mark) + piece(inner, mark == "`" ? .code : .strong) + piece(text[end], .mark)
            place = end.upperBound
            plain = place
        }
        return pieces + piece(text[plain...], .plain)
    }

    private static func piece(_ text: Substring, _ look: Piece.Look) -> [Piece] { text.isEmpty ? [] : [Piece(text: String(text), look: look)] }
}
