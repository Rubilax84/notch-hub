import SwiftUI

/// Hair lines behind a graph, hardly there: enough to tell how high it goes. They fade out towards what stands above the graph.
public struct GraphGrid: View {
    private let shape: GridShape

    /// The graph's own area is cut into `columns` and `rows`; the lines go on `above` and `below` it, in points.
    public init(columns: Int, rows: Int, above: CGFloat = 0, below: CGFloat = 0) {
        shape = GridShape(columns: columns, rows: rows, above: above, below: below)
    }

    public var body: some View {
        shape
            .stroke(.white.opacity(0.07), lineWidth: 0.5)
            .mask {
                LinearGradient(colors: [.clear, .white], startPoint: .top, endPoint: .center)
                    .padding(EdgeInsets(top: -shape.above, leading: 0, bottom: -shape.below, trailing: 0))
            }
            .accessibilityHidden(true)
    }
}

struct GridShape: Shape {
    let columns: Int
    let rows: Int
    let above: CGFloat
    let below: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard columns > 0, rows > 0, rect.height > 0 else { return path }
        let top = rect.minY - above, bottom = rect.maxY + below, step = rect.height / CGFloat(rows)
        for column in 1..<max(columns, 1) { // none at the edges, where the tile has its own
            let x = rect.minX + rect.width * CGFloat(column) / CGFloat(columns)
            path.move(to: CGPoint(x: x, y: top))
            path.addLine(to: CGPoint(x: x, y: bottom))
        }
        for y in stride(from: rect.maxY, through: top, by: -step) {
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        return path
    }
}
