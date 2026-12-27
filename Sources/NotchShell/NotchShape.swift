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
        let radius = max(0, min(bottomRadius, body.width / 2, body.height - flare))
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: body.minX, y: rect.minY + flare), control: CGPoint(x: body.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: body.minX, y: rect.maxY - radius))
        path.addArc(tangent1End: CGPoint(x: body.minX, y: rect.maxY), tangent2End: CGPoint(x: body.midX, y: rect.maxY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: body.maxX, y: rect.maxY), tangent2End: CGPoint(x: body.maxX, y: body.midY), radius: radius)
        path.addLine(to: CGPoint(x: body.maxX, y: rect.minY + flare))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: body.maxX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}
