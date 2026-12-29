import SwiftUI

/// Every curve of the surface, in one place.
///
/// One spring drives the width, height, corners and scale, so the shape and what is in it move as one body.
/// Springs keep their speed when interrupted. What is inside dissolves on curves of its own:
/// the old view is gone before it can be seen stretched, the new one comes when there is room for it.
public enum Motion {
    static let opening = Animation.spring(duration: 0.46, bounce: 0.2)
    static let closing = Animation.spring(duration: 0.36, bounce: 0)
    /// A new state or count in the closed surface, and one content in place of another in the open one.
    public static let change = Animation.smooth(duration: 0.32)
    /// The still edge of the closed surface comes as the light around it goes.
    static let edge = Animation.easeInOut(duration: 0.8)
    /// It is gone before the surface has grown.
    static let edgeLeaves = Animation.easeOut(duration: 0.1)
    /// When the springs have come to rest: a closed window may shrink, and what is in an open one keeps its place.
    public static let settled = Duration.milliseconds(700)

    /// For the open content. `scale` is how narrow the closed surface is beside the open one.
    static func content(scale: CGFloat) -> AnyTransition {
        .scale(scale: scale, anchor: .top).combined(with: dissolve(
            in: .easeOut(duration: 0.24).delay(0.06), out: .easeOut(duration: 0.14), radius: 10
        ))
    }

    /// For a content that takes the place of another while the surface stays open.
    public static var swap: AnyTransition {
        dissolve(in: .easeOut(duration: 0.24).delay(0.1), out: .easeOut(duration: 0.12), radius: 6)
    }

    /// For the symbol and number of the closed surface.
    static var compact: AnyTransition {
        dissolve(in: .easeOut(duration: 0.22).delay(0.14), out: .easeOut(duration: 0.1), radius: 4)
    }

    private static func dissolve(in appearing: Animation, out leaving: Animation, radius: CGFloat) -> AnyTransition {
        .asymmetric(
            insertion: AnyTransition(Dissolve(radius: radius)).animation(appearing),
            removal: AnyTransition(Dissolve(radius: radius)).animation(leaving)
        )
    }
}

private struct Dissolve: Transition {
    let radius: CGFloat

    func body(content: Content, phase: TransitionPhase) -> some View {
        content.opacity(phase.isIdentity ? 1 : 0).blur(radius: phase.isIdentity ? 0 : radius)
    }
}
