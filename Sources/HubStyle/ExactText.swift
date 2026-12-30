import AppKit
import SwiftUI

/// Text of which every character is seen, each in its stored order from left to right, with the breaks told apart:
/// a line that begins has its number, one that only goes on in the next row has an arrow, and a space at the end of a row is a dot.
/// These marks stand beside the text and are no part of it, for VoiceOver neither.
///
/// Plain `Text` turns letters that are written from the right around, together with what is between them, breaks lines without
/// telling, puts hyphens into long words, and draws nothing at all when it is some hundred thousand points tall.
public struct ExactText: View {
    private let text: String
    private let isQuiet: Bool
    private let rows: SignRows

    public init(_ text: String, size: CGFloat, isQuiet: Bool = false) {
        self.text = text
        self.isQuiet = isQuiet
        rows = SignRows(text, size: size)
    }

    public var body: some View {
        PieceStack(rows: rows) {
            ForEach(0..<rows.pieces, id: \.self) { Piece(rows: rows, index: $0, isQuiet: isQuiet) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: text))
        .accessibilityAddTraits(.isStaticText)
    }
}

/// One piece below the other, each as tall as its rows.
private struct PieceStack: Layout {
    let rows: SignRows

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let page = rows.page(for: proposal.width)
        return CGSize(width: page.width, height: page.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let page = rows.page(for: proposal.width)
        rows.placed = page
        for (index, piece) in subviews.enumerated() {
            let mine = page.rows[rows.piece(index, of: page)]
            let top = mine.first?.top ?? 0, bottom = mine.last.map { $0.top + $0.height } ?? 0
            piece.place(at: CGPoint(x: bounds.minX, y: bounds.minY + top), proposal: ProposedViewSize(width: bounds.width, height: bottom - top))
        }
    }
}

private struct Piece: View {
    let rows: SignRows
    let index: Int
    let isQuiet: Bool

    var body: some View {
        Canvas { context, size in
            guard size.height > 0 else { return }
            let page = rows.placed
            let mine = page.rows[rows.piece(index, of: page)]
            let style: QuietStyle = .quiet, quiet = style.resolve(in: context.environment)
            let words = (isQuiet ? quiet : .primary).resolve(in: context.environment).cgColor, marks = quiet.opacity(0.8).resolve(in: context.environment).cgColor
            context.translateBy(x: 0, y: -(mine.first?.top ?? 0))
            let arrow = context.resolve(Text(Image(systemName: "arrow.turn.down.right")).font(.system(size: rows.numbers.pointSize - 2, weight: .semibold)).foregroundStyle(quiet.opacity(0.8)))
            for row in mine where row.line == nil {
                context.draw(arrow, at: CGPoint(x: page.margin - 7, y: row.top + row.baseline - rows.font.xHeight / 2), anchor: .trailing)
            }
            context.withCGContext { drawing in
                let pen = SignPen(rows: rows, page: page, words: words, marks: marks, context: drawing)
                mine.forEach(pen.draw)
            }
        }
    }
}

/// Puts rows on the paper.
@MainActor
private struct SignPen {
    let rows: SignRows
    let page: SignRows.Page
    let words: CGColor
    let marks: CGColor
    let context: CGContext

    func draw(_ row: SignRows.Row) {
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        let baseline = row.top + row.baseline
        if rows.hasSeveralLines, let number = row.line {
            let line = SignSet.line(String(number), rows.numbers)
            put(line, at: CGPoint(x: page.margin - 7 - CTLineGetTypographicBounds(line, nil, nil, nil), y: baseline), marks)
        }
        let end = rows.signs[row.signs].lastIndex { $0.kind == .plain || $0.kind == .other }.map { $0 + 1 } ?? row.signs.lowerBound
        var x = page.margin, run = "", runStart = x
        func endRun() {
            if !run.isEmpty { put(SignSet.line(run, rows.font), at: CGPoint(x: runStart, y: baseline), words) }
            run = ""
        }
        for index in row.signs {
            let sign = rows.signs[index]
            switch sign.kind {
            // Plain ones are all of the same width: those that stand together are drawn together.
            case .plain:
                if run.isEmpty { runStart = x }
                run += sign.text
            case .other:
                endRun()
                put(SignSet.line(sign.text, rows.font), at: CGPoint(x: x + sign.shift, y: baseline), words)
            case .space, .tab:
                endRun()
                // Nothing comes after it to show that it is there.
                if index >= end { put(SignSet.line(sign.kind == .tab ? "→" : "·", rows.font), at: CGPoint(x: x, y: baseline), marks) }
            }
            x += rows.width(of: sign, at: x - page.margin)
        }
        endRun()
    }

    private func put(_ line: CTLine, at point: CGPoint, _ colour: CGColor) {
        context.setFillColor(colour)
        context.textPosition = point
        CTLineDraw(line, context)
    }
}
