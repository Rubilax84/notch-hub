import AppKit
import SwiftUI

/// A window over the menu bar that never takes the focus from the app in use.
final class NotchPanel: NSPanel {
    private let layer: ScreenLayer?

    init(content: some View, layer: ScreenLayer? = .shared) {
        self.layer = layer
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        canHide = false // the hub hides to give the keyboard back, and stays seen
        becomesKeyOnlyIfNeeded = true
        animationBehavior = .none
        let hosting = NSHostingView(rootView: content)
        hosting.safeAreaRegions = [] // the notch would push the content below itself
        hosting.sizingOptions = [] // the window decides its size, not the content
        contentView = hosting
    }

    override func orderFrontRegardless() {
        super.orderFrontRegardless()
        layer?.hold(self)
    }

    override var canBecomeKey: Bool { true }

    /// AppKit would move the window below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
