import SwiftUI

/// The notch: square at the top with outward curves, round at the bottom. Without a flare all four corners are round.
struct NotchShape: Shape, Equatable {
    var flare: CGFloat
    var bottomRadius: CGFloat
    var roundsTop: Bool

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(flare, bottomRadius) }
        set { (flare, bottomRadius) = (newValue.first, newValue.second) }
    }

    /// The surface without its flares, as a shape of the system. Glass in one of those is drawn by the window server; in a path of our own
    /// it is painted anew for each frame of the opening, which took 300 MB. Nothing is missing: the flares lie in the black of the housing.
    var body: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: roundsTop ? bottomRadius : 0, bottomLeadingRadius: bottomRadius, bottomTrailingRadius: bottomRadius,
            topTrailingRadius: roundsTop ? bottomRadius : 0, style: .continuous
        )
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

    /// Its edge as one line without the part that lies on the edge of the display: from the upper left down, along the bottom and up on the right.
    /// Half of its length is the middle of the bottom. A capsule has it all around, from the middle of its top.
    func contour(in rect: CGRect) -> Path {
        var path = Path()
        if roundsTop {
            let radius = min(bottomRadius, rect.height / 2)
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            for (corner, next) in [
                (CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.minX, y: rect.maxY)), (CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.maxY)),
                (CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.minY)), (CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.minX, y: rect.minY)),
            ] { path.addArc(tangent1End: corner, tangent2End: next, radius: radius) }
            path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
            return path
        }
        let body = rect.insetBy(dx: flare, dy: 0), radius = min(bottomRadius, body.width / 2, body.height)
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: body.minX, y: body.minY + flare), control: CGPoint(x: body.minX, y: body.minY))
        path.addArc(tangent1End: CGPoint(x: body.minX, y: body.maxY), tangent2End: CGPoint(x: body.maxX, y: body.maxY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: body.maxX, y: body.maxY), tangent2End: CGPoint(x: body.maxX, y: body.minY), radius: radius)
        path.addLine(to: CGPoint(x: body.maxX, y: body.minY + flare))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: body.maxX, y: body.minY))
        return path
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
