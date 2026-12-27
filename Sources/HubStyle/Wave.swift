import SwiftUI

/// What a figure did in the last while, as a soft line over its own light. The newest is at the right edge.
public struct Wave: View {
    public struct Point: Equatable, Sendable {
        /// 0 at the left edge, 1 at the right.
        public var place: Double
        /// 0 at the bottom, 1 at the top.
        public var value: Double

        public init(place: Double, value: Double) {
            self.place = place
            self.value = value
        }
    }

    private let lines: [[Point]]
    private let colors: [Color]

    /// Between two `lines` nothing is known. The colours go from the top down.
    public init(_ lines: [[Point]], colors: [Color]) {
        self.lines = lines
        self.colors = colors
    }

    public var body: some View {
        let gradient = LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
        ZStack {
            WaveShape(lines: lines, isFilled: true)
                .fill(gradient.opacity(0.42))
                .mask { LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .bottom) }
            WaveShape(lines: lines, isFilled: false)
                .stroke(gradient, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

struct WaveShape: Shape {
    let lines: [[Wave.Point]]
    let isFilled: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for line in lines {
            let points = line.map { CGPoint(x: rect.minX + rect.width * $0.place, y: rect.maxY - rect.height * min(max($0.value, 0), 1)) }
            guard let first = points.first, let last = points.last else { continue }
            path.move(to: first)
            if points.count == 1 { path.addLine(to: first) } // with round ends it is a dot
            let slopes = Self.slopes(points)
            for index in points.indices.dropFirst() {
                let from = points[index - 1], to = points[index], reach = (to.x - from.x) / 3
                path.addCurve(
                    to: to, control1: CGPoint(x: from.x + reach, y: from.y + slopes[index - 1] * reach),
                    control2: CGPoint(x: to.x - reach, y: to.y - slopes[index] * reach)
                )
            }
            if isFilled {
                path.addLine(to: CGPoint(x: last.x, y: rect.maxY))
                path.addLine(to: CGPoint(x: first.x, y: rect.maxY))
                path.closeSubpath()
            }
        }
        return path
    }

    /// How steep the line is at each point. Flat at every top and bottom, and never so steep that the curve would leave the points
    /// it goes between: a line above the highest figure would be a figure nobody has measured.
    private static func slopes(_ points: [CGPoint]) -> [CGFloat] {
        let steps = zip(points, points.dropFirst()).map { $1.x > $0.x ? ($1.y - $0.y) / ($1.x - $0.x) : 0 }
        guard let first = steps.first, let last = steps.last else { return points.map { _ in 0 } }
        return [first] + zip(steps, steps.dropFirst()).map { before, after in
            before * after <= 0 ? 0 : 2 * before * after / (before + after)
        } + [last]
    }
}
