import CoreGraphics

/// What stands at the top of a display around its camera, in screen coordinates.
enum Camera: Equatable {
    /// A black housing, one piece with the edge of the display.
    case notch(CGRect)
    /// The Dynamic Island, which macOS draws and widens itself. The point is under its middle, where the menu bar ends.
    case island(below: CGPoint)

    /// From what `NSScreen` reports. `nil` where the picture has no camera in it, or lies wholly below it.
    init?(display: CGRect, visible: CGRect, safeTop: CGFloat, left: CGRect?, right: CGRect?) {
        guard safeTop > 0, let left, let right else { return nil }
        // Only the widths of both areas: Apple does not say in which coordinates they are on a second display.
        let gap = CGRect(
            x: display.minX + left.width, y: display.maxY - safeTop,
            width: display.width - left.width - right.width, height: safeTop
        )
        if gap.width < Self.narrowestNotch * gap.height {
            self = .island(below: CGPoint(x: gap.midX, y: min(gap.minY, visible.maxY)))
        } else {
            self = .notch(gap)
        }
    }

    /// In heights of its own. Points will not do: a notch is 111 of them wide at the largest text, and an island about 60, or 140
    /// while the microphone is on. But at every scale a notch is over five times as wide as it is high, and the island's gap under four.
    private static let narrowestNotch: CGFloat = 4.5
}
