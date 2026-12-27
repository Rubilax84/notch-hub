import HubStyle
import SwiftUI

/// Tiles in their order, one below the other: two halves that follow each other share a row and its height.
struct TileGrid: Layout {
    static let spacing = TileSurface.spacing

    /// Which tiles stand in which row.
    static func rows(of widths: [ModuleTile.Width]) -> [Range<Int>] {
        var rows: [Range<Int>] = [], index = 0
        while index < widths.count {
            let isPair = widths[index] == .half && index + 1 < widths.count && widths[index + 1] == .half
            rows.append(index..<index + (isPair ? 2 : 1))
            index += isPair ? 2 : 1
        }
        return rows
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        return CGSize(width: width, height: frames(of: subviews, in: width).map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(of: subviews, in: bounds.width)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func frames(of subviews: Subviews, in width: CGFloat) -> [CGRect] {
        var top: CGFloat = 0
        return Self.rows(of: subviews.map { $0[TileWidth.self] }).flatMap { row in
            let share = (width - CGFloat(row.count - 1) * Self.spacing) / CGFloat(row.count)
            let height = row.map { subviews[$0].sizeThatFits(ProposedViewSize(width: share, height: nil)).height }.max() ?? 0
            defer { top += height + Self.spacing }
            return row.indices.map { CGRect(x: CGFloat($0 - row.lowerBound) * (share + Self.spacing), y: top, width: share, height: height) }
        }
    }
}

struct TileWidth: LayoutValueKey { static let defaultValue = ModuleTile.Width.full }
