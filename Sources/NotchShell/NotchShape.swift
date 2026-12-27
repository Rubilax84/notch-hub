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
        let radius = min(bottomRadius, body.width / 2, body.height)
        // The system's own corner, so that it runs alongside those of the tiles in it.
        let path = Path(roundedRect: body, cornerRadii: RectangleCornerRadii(bottomLeading: radius, bottomTrailing: radius), style: .continuous)
        return flare > 0 ? path.union(flares(beside: body)) : path
    }

    /// The outward curves at the top. They reach a little into the body, or a seam would be left between them.
    private func flares(beside body: CGRect) -> Path {
        var path = Path()
        for (edge, out) in [(body.minX, -flare), (body.maxX, flare)] {
            path.move(to: CGPoint(x: edge + out, y: body.minY))
            path.addQuadCurve(to: CGPoint(x: edge, y: body.minY + flare), control: CGPoint(x: edge, y: body.minY))
            path.addLine(to: CGPoint(x: edge - out / 2, y: body.minY + flare))
            path.addLine(to: CGPoint(x: edge - out / 2, y: body.minY))
            path.closeSubpath()
        }
        return path
    }
}
