import SwiftUI

/// A thin line inside the edge of the closed surface, for as long as something waits or has failed. It does not move.
struct StillEdge: View {
    let shape: NotchShape
    /// `nil` for none.
    let color: Color?
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        // Always there, and only its colour comes and goes: a line that was taken out would stand still inside the surface that opens around it.
        Contour(shape: shape)
            .stroke(lineWidth: contrast == .increased ? 4 : 2) // the outer half is clipped away
            .animation(color == nil ? Motion.edgeLeaves : Motion.edge) { $0.foregroundStyle(color?.opacity(contrast == .increased ? 1 : 0.6) ?? .clear) }
            .clipShape(shape)
            .allowsHitTesting(false)
            .accessibilityHidden(true) // the words say it
    }
}

private struct Contour: Shape {
    var shape: NotchShape

    var animatableData: NotchShape.AnimatableData {
        get { shape.animatableData }
        set { shape.animatableData = newValue }
    }

    func path(in rect: CGRect) -> Path { shape.contour(in: rect) }
}
