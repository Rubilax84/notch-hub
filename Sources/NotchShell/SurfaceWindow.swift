import AppKit
import SwiftUI

/// The window of one surface: when it takes which size.
@MainActor
final class SurfaceWindow {
    private(set) var panel: NotchPanel?
    /// The window shrinks after the closing animation, so that nothing is cut off.
    private let shrinkDelay: Duration
    private var shrinkTimer: Task<Void, Never>?

    init(content: some View, frame: CGRect, shrinkDelay: Duration) {
        self.shrinkDelay = shrinkDelay
        let panel = NotchPanel(content: content)
        self.panel = panel
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
    }

    /// The window grows before the content changes, and the content is laid out in it at once.
    /// Otherwise the move to the new middle and top of the window would join the animation,
    /// and the surface would travel to the notch instead of growing out of it.
    ///
    /// It shrinks only after the content has: whoever asks, a surface that is still closing is not cut off.
    func fit(to frame: CGRect, atOnce: Bool = false) {
        guard let panel else { return }
        shrinkTimer?.cancel()
        if atOnce || frame.contains(panel.frame) {
            panel.setFrame(frame, display: true)
            panel.contentView?.layoutSubtreeIfNeeded()
            return
        }
        shrinkTimer = Task { [weak self, shrinkDelay] in
            try? await Task.sleep(for: shrinkDelay)
            guard !Task.isCancelled else { return }
            self?.panel?.setFrame(frame, display: true)
        }
    }

    func remove() {
        shrinkTimer?.cancel()
        guard let panel else { return }
        self.panel = nil
        panel.ignoresMouseEvents = true
        NSAnimationContext.runAnimationGroup { _ in panel.animator().alphaValue = 0 } completionHandler: {
            MainActor.assumeIsolated { panel.orderOut(nil) }
        }
    }
}
