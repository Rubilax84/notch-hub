import AppKit
import SwiftUI

/// A window over the menu bar that never takes the focus from the app in use.
final class NotchPanel: NSPanel {
    private let layer: ScreenLayer?

    convenience init(content: some View, layer: ScreenLayer? = .shared) {
        let hosting = NSHostingView(rootView: content)
        hosting.safeAreaRegions = [] // the notch would push the content below itself
        hosting.sizingOptions = [] // the window decides its size, not the content
        self.init(view: hosting, layer: layer)
    }

    init(view: NSView, layer: ScreenLayer? = .shared) {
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
        contentView = view
    }

    func fadeIn() {
        alphaValue = 0
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.6
            animator().alphaValue = 1
        }
    }

    /// Nobody can click it any more, and it is gone in a moment. AppKit tells of the end of an animation only while a display is awake,
    /// so nothing waits for that.
    func fadeAway() {
        ignoresMouseEvents = true
        let time = 0.25
        NSAnimationContext.runAnimationGroup { context in
            context.duration = time
            animator().alphaValue = 0
        }
        Task {
            try? await Task.sleep(for: .seconds(time))
            // Set plainly it ends the animation. With the displays asleep that would go on until they wake, and AppKit keeps the window as long.
            alphaValue = 0
            orderOut(nil)
        }
    }

    override func orderFrontRegardless() {
        super.orderFrontRegardless()
        layer?.hold(self)
    }

    override var canBecomeKey: Bool { true }

    /// AppKit would move the window below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
