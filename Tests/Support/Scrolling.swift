import AppKit

extension NSPanel {
    /// As a finger on the trackpad does it, all at once. `rest` is how much is left below.
    public func scrollToEnd(leaving rest: CGFloat = 0) {
        func scroller(_ view: NSView) -> NSScrollView? { view as? NSScrollView ?? view.subviews.lazy.compactMap(scroller).first }
        guard let document = contentView.flatMap(scroller)?.documentView else { return }
        document.scroll(CGPoint(x: 0, y: document.isFlipped ? document.frame.height - document.visibleRect.height - rest : rest))
    }
}
