import AppKit

/// Finds displays that a full screen app has taken whole.
///
/// macOS shows a window that joins all spaces over full screen apps too, and has no public way to ask
/// whether a display is in full screen. But an ordinary window reaches the very top only when the menu bar is gone.
enum CoveredDisplays {
    /// All rectangles have their origin at the top left, as Core Graphics gives them.
    static func isCovered(_ display: CGRect, by windows: [CGRect]) -> Bool {
        let top = CGPoint(x: display.midX, y: display.minY + 1)
        return windows.contains { $0.contains(top) }
    }

    /// Bounds only: titles would need the permission to record the screen.
    static func ordinaryWindows() -> [CGRect] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] ?? []
        return list.compactMap { window in
            guard window[kCGWindowLayer] as? Int == 0, let bounds = window[kCGWindowBounds] as? NSDictionary else { return nil }
            return CGRect(dictionaryRepresentation: bounds)
        }
    }
}
