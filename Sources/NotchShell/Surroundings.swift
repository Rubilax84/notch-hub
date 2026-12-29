import AppKit

/// What the shell asks the Mac around it, and tells it.
@MainActor
struct Surroundings {
    var screens: () -> [Screen] = {
        let windows = CoveredDisplays.ordinaryWindows()
        return NSScreen.screens.compactMap { Screen($0, windows: windows) }
    }
    var pointer: () -> CGPoint = { NSEvent.mouseLocation }
    var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    /// Has VoiceOver say something, wherever its cursor is.
    var announce: (String) -> Void = { words in
        NSAccessibility.post(element: NSApplication.shared, notification: .announcementRequested, userInfo: [
            .announcement: words, .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }
}

/// The displays there are now, for whoever says where the hub is.
public enum Displays {
    /// Told by macOS whenever they are others.
    public static let change = NSApplication.didChangeScreenParametersNotification

    /// One of them has a notch, in which the hub always is.
    @MainActor
    public static func haveNotch() -> Bool { haveNotch(NSScreen.screens.map(Camera.init)) }

    static func haveNotch(_ cameras: [Camera?]) -> Bool { cameras.contains { if case .notch = $0 { true } else { false } } }
}

private extension Camera {
    @MainActor
    init?(_ screen: NSScreen) {
        self.init(
            display: screen.frame, visible: screen.visibleFrame, safeTop: screen.safeAreaInsets.top,
            left: screen.auxiliaryTopLeftArea, right: screen.auxiliaryTopRightArea
        )
    }
}

extension Screen {
    @MainActor
    init?(_ screen: NSScreen, windows: [CGRect]) {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
        let id = number.uint32Value
        self.init(id: id, frame: screen.frame, camera: Camera(screen), isCovered: CoveredDisplays.isCovered(CGDisplayBounds(id), by: windows))
    }
}
