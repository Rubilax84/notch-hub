import AppKit

/// The menu bar of the hub, seen only while its settings are in front. Without it Command-W and the like do nothing.
@MainActor
enum MainMenu {
    /// `update` is `nil` where the app cannot look for a new version.
    static func make(update: (() -> Void)? = nil, settings: @escaping () -> Void) -> NSMenu {
        let app = NSMenu(title: "Notch Hub")
        if let update {
            app.addItem(ActionItem("Check for Updates…", key: "", action: update))
            app.addItem(.separator())
        }
        app.addItem(ActionItem("Settings…", key: ",", action: settings))
        app.addItem(.separator())
        app.addItem(withTitle: "Quit Notch Hub", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
        let bar = NSMenu()
        for menu in [app, window] {
            let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
            item.submenu = menu
            bar.addItem(item)
        }
        return bar
    }
}

private final class ActionItem: NSMenuItem {
    private let run: () -> Void

    init(_ title: String, key: String, action: @escaping () -> Void) {
        run = action
        super.init(title: title, action: #selector(pressed), keyEquivalent: key)
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("made in code only") }

    @objc private func pressed() { run() }
}
