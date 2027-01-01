import AppKit
import SwiftUI

/// The settings of the hub, in a window as macOS has it for them: the panes in the toolbar, the name of the pane in the title.
@MainActor
public final class SettingsWindow: NSObject, NSWindowDelegate {
    static let width: CGFloat = 480

    private let panes: [SettingsPane]
    private let onLook: () -> Void
    private let onClose: () -> Void
    private let leave: () -> Void
    private(set) var window: NSWindow?

    /// `onLook` is called whenever the user turns to the window: what it shows may have been changed elsewhere meanwhile.
    /// `onClose` is called when it is closed. Its panes are not told: they are kept as they are.
    public convenience init(_ panes: [SettingsPane], onClose: @escaping () -> Void = {}, onLook: @escaping () -> Void) {
        self.init(panes, onClose: onClose, onLook: onLook, leave: Self.giveBackTheKeyboard)
    }

    init(_ panes: [SettingsPane], onClose: @escaping () -> Void = {}, onLook: @escaping () -> Void, leave: @escaping () -> Void) {
        self.panes = panes
        self.onClose = onClose
        self.onLook = onLook
        self.leave = leave
    }

    public func show() {
        prepare()
        onLook() // also where macOS does not give us the keyboard
        NSApplication.shared.activate()
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless() // macOS may refuse to bring the app forward: then the window is seen at least
    }

    /// One window, which keeps its place and its pane until the app ends.
    func prepare() {
        guard window == nil else { return }
        let tabs = NSTabViewController()
        tabs.tabStyle = .toolbar
        for pane in panes {
            let page = NSHostingController(rootView: pane.content().formStyle(.grouped).frame(width: Self.width).fixedSize(horizontal: false, vertical: true))
            page.sizingOptions = .preferredContentSize
            page.title = pane.title // the window takes its title from here
            let item = NSTabViewItem(viewController: page)
            item.label = pane.title
            item.image = NSImage(systemSymbolName: pane.symbol, accessibilityDescription: nil)
            tabs.addTabViewItem(item)
        }
        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenNone]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        self.window = window
    }

    public func windowDidBecomeKey(_ notification: Notification) { onLook() }
    public func windowWillClose(_ notification: Notification) {
        onClose()
        leave()
    }

    /// The hub has no other window that wants the keyboard. Left alone, AppKit hands it to the surface around the notch, where a key could
    /// press a button. Hiding gives it back to the app that had it before, and only when it is ours; the surfaces never hide.
    private static func giveBackTheKeyboard() {
        guard NSApplication.shared.isActive else { return }
        NSApplication.shared.hide(nil)
        NSApplication.shared.unhideWithoutActivation()
    }
}
