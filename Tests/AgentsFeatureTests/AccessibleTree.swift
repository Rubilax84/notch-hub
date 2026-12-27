import AppKit

extension NSPanel {
    /// As a finger on the trackpad does it, all at once.
    func scrollToEnd() {
        func scroller(_ view: NSView) -> NSScrollView? { view as? NSScrollView ?? view.subviews.lazy.compactMap(scroller).first }
        guard let document = contentView.flatMap(scroller)?.documentView else { return }
        document.scroll(CGPoint(x: 0, y: document.isFlipped ? document.frame.height : 0))
    }
}

/// A window as VoiceOver finds it.
@MainActor
struct AccessibleTree {
    let elements: [NSObject]

    init(_ panel: NSPanel) {
        // SwiftUI describes itself only to someone who asks for more than the usual. The call is old, and has no successor.
        let wakeUp = NSSelectorFromString("accessibilitySetValue:forAttribute:")
        NSApplication.shared.perform(wakeUp, with: true, with: "AXEnhancedUserInterface")
        panel.contentView?.layoutSubtreeIfNeeded()
        elements = panel.contentView.map { Self.below($0, 0) } ?? []
    }

    func button(_ title: String) -> NSObject? {
        elements.first { $0.value(forKey: "accessibilityRole") as? String == "AXButton" && Self.words($0) == title }
    }

    /// All that can be read out, in order. A plain text carries its words as its value.
    var words: [String] { elements.compactMap { Self.words($0) ?? $0.value(forKey: "accessibilityValue") as? String } }

    private static func words(_ element: NSObject) -> String? {
        ["accessibilityLabel", "accessibilityTitle"].compactMap { element.value(forKey: $0) as? String }.first { !$0.isEmpty }
    }

    private static func below(_ element: NSObject, _ depth: Int) -> [NSObject] {
        guard depth < 40, element.responds(to: #selector(NSAccessibilityElement.accessibilityChildren)) else { return [] }
        let children = element.value(forKey: "accessibilityChildren") as? [NSObject] ?? []
        return [element] + children.flatMap { below($0, depth + 1) }
    }
}
