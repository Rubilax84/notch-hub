import AppKit
@testable import NotchHub
@testable import SettingsWindow
import Testing

@MainActor
struct SettingsTests {
    private final class Item: LoginItem {
        var isEnabled = false
        func enable() { isEnabled = true }
        func disable() { isEnabled = false }
        func openSettings() {}
    }

    @Test func theMenuBarHasTheUsualKeys() throws {
        var opened = 0
        let bar = MainMenu.make { opened += 1 }, items = bar.items.flatMap { $0.submenu?.items ?? [] }
        #expect(items.filter { !$0.isSeparatorItem }.map { "\($0.title) \($0.keyEquivalent)" } == ["Settings… ,", "Quit Notch Hub q", "Close w"])
        #expect(items.allSatisfy { $0.isSeparatorItem || $0.keyEquivalentModifierMask == .command })
        let settings = try #require(items.first)
        _ = NSApplication.shared.sendAction(try #require(settings.action), to: settings.target, from: settings)
        #expect(opened == 1)
    }

    /// A picture to look at, where asked for: `NOTCH_PICTURES=<folder>`.
    @Test func theGeneralPaneHasTheSwitchAndTheWayOut() throws {
        let login = OpenAtLogin(Item())
        login.turn(on: true)
        let settings = SettingsWindow([.general(login, version: "0.1.0")], onLook: {}, leave: {})
        settings.prepare()
        let window = try #require(settings.window), view = try #require(window.contentView?.superview)
        window.layoutIfNeeded()
        #expect(window.title == "General")
        #expect(window.contentLayoutRect.height > 100 && window.contentLayoutRect.height < 400)
        guard let folder = ProcessInfo.processInfo.environment["NOTCH_PICTURES"] else { return }
        RunLoop.main.run(until: .now + 0.3)
        let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: picture)
        try picture.representation(using: .png, properties: [:])?.write(to: URL(filePath: folder).appending(path: "settings-general.png"))
    }
}
