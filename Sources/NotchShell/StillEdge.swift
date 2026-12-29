import SwiftUI

/// A thin line inside the edge of the closed surface, for as long as something waits or has failed. It does not move.
struct StillEdge: View {
    let shape: NotchShape
    /// `nil` for none.
    let color: Color?
    @Environment(\.colorSchemeContrast) private var contrast

    /// As the light goes.
    static let fade = 0.8

    var body: some View {
        ZStack {
            if let color {
                Contour(shape: shape)
                    .stroke(color.opacity(contrast == .increased ? 1 : 0.6), lineWidth: contrast == .increased ? 4 : 2) // the outer half is clipped away
                    .clipShape(shape)
                    .transition(.opacity.animation(.easeInOut(duration: Self.fade))) // only this: its form moves with the surface
            }
        }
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
