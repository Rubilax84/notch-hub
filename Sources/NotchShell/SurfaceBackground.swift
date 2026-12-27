import SwiftUI

/// The body of the surface. At the camera it is as black as the housing; away from it, it turns into dark glass.
struct SurfaceBackground: View {
    let shape: NotchShape
    let isOpen: Bool
    /// The row joined to the camera housing; 0 where there is none.
    let housingHeight: CGFloat
    @Environment(\.colorSchemeContrast) private var contrast

    /// A closed notch is one piece with the housing: no glass, no edge of its own.
    private var isGlass: Bool { isOpen || housingHeight == 0 }

    var body: some View {
        ZStack {
            shadow
            Color.clear.glassEffect(isGlass ? .regular : .identity, in: shape)
            VStack(spacing: 0) {
                Color.black.frame(height: housingHeight)
                LinearGradient(colors: [.black.opacity(housingHeight > 0 ? 1 : 0.5), .black.opacity(isGlass ? 0.5 : 1)], startPoint: .top, endPoint: .bottom)
            }
            .clipShape(shape)
            rim
        }
    }

    /// Light caught by the lower edge. It fades out upwards, where the surface joins the housing.
    private var rim: some View {
        shape
            .stroke(
                LinearGradient(colors: [.white.opacity(housingHeight > 0 ? 0 : 0.12), .white.opacity(contrast == .increased ? 0.7 : 0.3)], startPoint: .top, endPoint: .bottom),
                lineWidth: 1.5 // the outer half is clipped away
            )
            .clipShape(shape)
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
