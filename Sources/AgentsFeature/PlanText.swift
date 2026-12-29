import HubStyle
import SwiftUI

/// A plan as a text for a person: headings stand out, and the lines of a list hang behind their number. The marks of Markdown stay, faintly,
/// for a heading or a link that is only shown as one could hide a part.
struct PlanText: View {
    enum Row: Equatable {
        case line(PlanLine)
        case empty(Int)
    }

    /// Each is a view of its own, and takes its time. A plan of more is drawn as a command is, which takes any number. A lazy stack is no way
    /// out: it only guesses how tall the rest is, and was seen to call the plan read to its end with much of it below.
    nonisolated static let mostRows = 300

    let text: String

    var body: some View {
        if let rows = Self.rows(of: text) {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(rows.indices, id: \.self) { RowView(row: rows[$0], isFirst: $0 == 0) }
            }
        } else {
            ExactText(text, size: 12)
        }
    }

    /// `nil` when there are too many. Empty lines at the end say nothing.
    nonisolated static func rows(of text: String) -> [Row]? {
        var rows: [Row] = [], empty = 0
        for line in PlanLine.all(of: text) {
            if line.written.isEmpty { empty += 1; continue }
            if empty > 0 { rows.append(.empty(empty)) }
            empty = 0
            rows.append(.line(line))
            if rows.count > mostRows { return nil }
        }
        return rows
    }
}

private struct RowView: View {
    /// More empty lines than these are told by their number: a gap as tall as they are would look like the end.
    private static let mostEmpty = 3
    /// No indent takes the words out of sight.
    private static let widestIndent: CGFloat = 120

    let row: PlanText.Row
    let isFirst: Bool

    var body: some View {
        switch row {
        case .empty(let count) where count <= Self.mostEmpty: Color.clear.frame(width: 1, height: CGFloat(count) * 5)
        case .empty(let count): Text("\(count) empty lines").font(.system(size: 11.5)).foregroundStyle(.quiet).padding(.vertical, 4)
        case .line(let line): lineView(line)
        }
    }

    @ViewBuilder private func lineView(_ line: PlanLine) -> some View {
        if PlanWords.isShownByText(line) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                if case .item(let mark) = line.kind {
                    Text(verbatim: mark).monospacedDigit().frame(minWidth: mark.count > 1 ? 20 : 0, alignment: .leading) // 9 and 10 have their words at one edge
                }
                PlanWords(line: line)
            }
            .font(.system(size: 13))
            .padding(.leading, min(line.indent.reduce(0) { $0 + ($1 == "\t" ? 32 : 8) }, Self.widestIndent))
            .padding(.top, isHeading(line) && !isFirst ? 6 : 0)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: line.written))
            .accessibilityAddTraits(isHeading(line) ? [.isStaticText, .isHeader] : .isStaticText)
        } else {
            ExactText(line.written, size: 12)
        }
    }

    private func isHeading(_ line: PlanLine) -> Bool { if case .heading = line.kind { true } else { false } }
}

/// The words of one line, each piece in its look.
struct PlanWords: View {
    let line: PlanLine
    @Environment(\.self) private var environment

    var body: some View {
        let quiet: QuietStyle = .quiet
        Text(words(quiet: quiet.resolve(in: environment))).fixedSize(horizontal: false, vertical: true)
    }

    /// Code is no language: with letters written from the right the system would turn its parts around.
    nonisolated static func isShownByText(_ line: PlanLine) -> Bool {
        ProseText.isPlain(line.words.replacing("\t", with: " ")) && !line.pieces.contains { $0.look == .code && ProseText.turnsAround($0.text) }
    }

    private func words(quiet: Color) -> AttributedString {
        // Nothing comes after the spaces at the end to show that they are there.
        let end = line.words.reversed().prefix { $0 == " " }.count
        var all = AttributedString()
        for (index, piece) in line.pieces.enumerated() {
            let text = index == line.pieces.count - 1 ? String(piece.text.dropLast(end)) : piece.text
            var part = AttributedString(WholeText.breakable(text.replacing("\t", with: "    ")))
            part.font = font(of: piece.look)
            if piece.look == .mark { part.foregroundColor = quiet }
            all += part
        }
        var dots = AttributedString(String(repeating: "·", count: end))
        dots.foregroundColor = quiet
        return all + dots
    }

    private func font(of look: PlanLine.Piece.Look) -> Font {
        switch (look, line.kind) {
        case (_, .code), (.code, _): .system(size: 12, design: .monospaced)
        case (_, .heading(1)): .system(size: 14, weight: .semibold)
        case (_, .heading), (.strong, _): .system(size: 13, weight: .semibold)
        case (.plain, _), (.mark, _): .system(size: 13)
        }
    }
}
