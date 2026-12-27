import AppKit
import SwiftUI

/// A window over the menu bar that never takes the focus from the app in use.
final class NotchPanel: NSPanel {
    init(content: some View) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1)
        // Without `.fullScreenAuxiliary` the system keeps it out of full screen spaces.
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        animationBehavior = .none
        let hosting = NSHostingView(rootView: content)
        hosting.safeAreaRegions = [] // the notch would push the content below itself
        hosting.sizingOptions = [] // the window decides its size, not the content
        contentView = hosting
    }

    override var canBecomeKey: Bool { true }

    /// AppKit would move the window below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
