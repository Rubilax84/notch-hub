import SwiftUI

/// The body of the surface. At the camera it is as black as the housing; away from it, a little of the glass behind is seen.
/// Open, it is so dark that words on its coloured tiles can be read over any wallpaper.
struct SurfaceBackground: View {
    let shape: NotchShape
    let isOpen: Bool
    /// The row joined to the camera housing; 0 where there is none.
    let housingHeight: CGFloat
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    /// How much of the glass an open surface covers.
    static let openCover = 0.94
    static let openColor = Color(red: 0.05, green: 0.055, blue: 0.08)
    /// Of the closed capsule: the small coloured words on it can be read over any wallpaper too.
    static let capsuleCover = 0.75

    /// A closed notch is one piece with the housing: no glass, no edge of its own.
    private var isGlass: Bool { isOpen || housingHeight == 0 }

    var body: some View {
        ZStack {
            shadow
            Color.clear.glassEffect(isGlass ? .regular : .identity, in: shape.body).padding(.horizontal, shape.flare)
            VStack(spacing: 0) {
                Color.black.frame(height: housingHeight)
                LinearGradient(colors: [.black.opacity(housingHeight > 0 ? 1 : cover), (isOpen ? Self.openColor : .black).opacity(isGlass ? cover : 1)], startPoint: .top, endPoint: .bottom)
            }
            .clipShape(shape)
            rim
        }
    }

    private var cover: Double { reduceTransparency ? 1 : isOpen ? Self.openCover : Self.capsuleCover }

    /// Light caught by the lower edge. It fades out upwards, where the surface joins the housing.
    /// One colour under a mask, not a line of many colours: that one is painted anew for each frame of the opening, and each frame waits for it.
    private var rim: some View {
        let light = contrast == .increased ? 0.7 : 0.3
        return shape
            .stroke(.white.opacity(light), lineWidth: 1.5) // the outer half is clipped away
            .clipShape(shape)
            .mask { LinearGradient(colors: [.black.opacity(housingHeight > 0 ? 0 : 0.12 / light), .black], startPoint: .top, endPoint: .bottom) }
            .opacity(isGlass ? 1 : 0)
    }

    /// Only what falls outside: under the glass it would darken it.
    private var shadow: some View {
        shape
            .fill(.black)
            .shadow(color: .black.opacity(isOpen ? 0.3 : 0), radius: 3, y: 1)
            .shadow(color: .black.opacity(isOpen ? 0.5 : 0), radius: 20, y: 10)
            .mask { Outside(shape: shape).fill(style: FillStyle(eoFill: true)) }
    }
}

/// Everything around a shape, as far as its shadow reaches.
private struct Outside: Shape {
    var shape: NotchShape

    var animatableData: NotchShape.AnimatableData {
        get { shape.animatableData }
        set { shape.animatableData = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path(rect.insetBy(dx: -80, dy: -80))
        path.addPath(shape.path(in: rect))
        return path
    }
}
