import AppKit

extension NSPanel {
    /// As a finger on the trackpad does it, all at once.
    func scrollToEnd() {
        func scroller(_ view: NSView) -> NSScrollView? { view as? NSScrollView ?? view.subviews.lazy.compactMap(scroller).first }
        guard let document = contentView.flatMap(scroller)?.documentView else { return }
        document.scroll(CGPoint(x: 0, y: document.isFlipped ? document.frame.height : 0))
    }
}
