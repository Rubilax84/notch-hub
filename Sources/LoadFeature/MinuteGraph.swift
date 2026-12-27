import LoadCore
import SwiftUI

/// The use of the processor in the last minute, from nothing at the bottom to all cores at the top.
/// The row says the figure itself, so VoiceOver passes this by.
struct MinuteGraph: View {
    let lastMinute: LastMinute

    var body: some View {
        let lines = lastMinute.lines
        ZStack {
            MinuteShape(lines: lines, isFilled: true)
                .fill(LinearGradient(colors: [.white.opacity(0.3), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom))
            MinuteShape(lines: lines, isFilled: false)
                .stroke(.white.opacity(0.85), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
        .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.2)).frame(height: 1) }
        .accessibilityHidden(true)
    }
}

struct MinuteShape: Shape {
    let lines: [[LastMinute.Point]]
    let isFilled: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for line in lines {
            let points = line.map { CGPoint(x: rect.minX + rect.width * $0.place, y: rect.maxY - rect.height * min(max($0.use, 0), 1)) }
            guard let first = points.first, let last = points.last else { continue }
            path.move(to: isFilled ? CGPoint(x: first.x, y: rect.maxY) : first)
            points.forEach { path.addLine(to: $0) }
            if isFilled {
                path.addLine(to: CGPoint(x: last.x, y: rect.maxY))
                path.closeSubpath()
            }
        }
        return path
    }
}
