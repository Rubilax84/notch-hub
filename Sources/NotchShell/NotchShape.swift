import SwiftUI

/// The notch: square at the top with outward curves, round at the bottom. Without a flare all four corners are round.
struct NotchShape: Shape {
    var flare: CGFloat
    var bottomRadius: CGFloat
    var roundsTop: Bool

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(flare, bottomRadius) }
        set { (flare, bottomRadius) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        if roundsTop {
            return Path(roundedRect: rect, cornerRadius: min(bottomRadius, rect.height / 2), style: .continuous)
        }
        let body = rect.insetBy(dx: flare, dy: 0)
        // A continuous corner starts further out than a circle of the same radius and bends into it gradually.
        let reach = max(0, min(bottomRadius * 1.28, body.width / 2, body.height - flare))
        let pull = reach * 0.29
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: body.minX, y: rect.minY + flare), control: CGPoint(x: body.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: body.minX, y: rect.maxY - reach))
        path.addCurve(
            to: CGPoint(x: body.minX + reach, y: rect.maxY),
            control1: CGPoint(x: body.minX, y: rect.maxY - pull), control2: CGPoint(x: body.minX + pull, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: body.maxX - reach, y: rect.maxY))
        path.addCurve(
            to: CGPoint(x: body.maxX, y: rect.maxY - reach),
            control1: CGPoint(x: body.maxX - pull, y: rect.maxY), control2: CGPoint(x: body.maxX, y: rect.maxY - pull)
        )
        path.addLine(to: CGPoint(x: body.maxX, y: rect.minY + flare))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: body.maxX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}
