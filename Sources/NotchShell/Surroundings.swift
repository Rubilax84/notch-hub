import AppKit

/// What the shell asks the Mac around it, and tells it.
@MainActor
struct Surroundings {
    var screens: () -> [Screen] = {
        let windows = CoveredDisplays.ordinaryWindows()
        return NSScreen.screens.compactMap { Screen($0, windows: windows) }
    }
    var pointer: () -> CGPoint = { NSEvent.mouseLocation }
    /// Has VoiceOver say something, wherever its cursor is.
    var announce: (String) -> Void = { words in
        NSAccessibility.post(element: NSApplication.shared, notification: .announcementRequested, userInfo: [
            .announcement: words, .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }
}

extension Screen {
    @MainActor
    init?(_ screen: NSScreen, windows: [CGRect]) {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
        var notch: CGSize?
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea, screen.safeAreaInsets.top > 0 {
            notch = CGSize(width: right.minX - left.maxX, height: screen.safeAreaInsets.top)
        }
        let id = number.uint32Value
        self.init(id: id, frame: screen.frame, notch: notch, isCovered: CoveredDisplays.isCovered(CGDisplayBounds(id), by: windows))
    }
}
