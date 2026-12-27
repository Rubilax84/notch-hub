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
        let camera = Camera(
            display: screen.frame, visible: screen.visibleFrame, safeTop: screen.safeAreaInsets.top,
            left: screen.auxiliaryTopLeftArea, right: screen.auxiliaryTopRightArea
        )
        let id = number.uint32Value
        self.init(id: id, frame: screen.frame, camera: camera, isCovered: CoveredDisplays.isCovered(CGDisplayBounds(id), by: windows))
    }
}
