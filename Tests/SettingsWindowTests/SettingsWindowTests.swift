import AppKit
@testable import SettingsWindow
import SwiftUI
import Testing

/// The window is made and never shown, so that a test run takes nobody's keyboard.
@MainActor
struct SettingsWindowTests {
    private final class Calls { var looks = 0, leaves = 0, closes = 0 }
    private let calls = Calls()

    private func made(_ panes: [SettingsPane]) -> SettingsWindow {
        _ = NSApplication.shared
        let settings = SettingsWindow(panes, onClose: { [calls] in calls.closes += 1 }, onLook: { [calls] in calls.looks += 1 }, leave: { [calls] in calls.leaves += 1 })
        settings.prepare()
        return settings
    }

    private func pane(_ title: String, rows: Int = 1) -> SettingsPane {
        SettingsPane(title: title, symbol: "gearshape") { Form { ForEach(0..<rows, id: \.self) { Text("Row \($0)") } } }
    }

    @Test func eachPaneIsATabWithItsNameAndPicture() throws {
        let window = try #require(made([pane("General"), pane("Plugins")]).window)
        let tabs = try #require(window.contentViewController as? NSTabViewController)
        #expect(tabs.tabStyle == .toolbar && tabs.tabViewItems.map(\.label) == ["General", "Plugins"])
        #expect(tabs.tabViewItems.allSatisfy { $0.image != nil })
        #expect(window.title == "General")
        tabs.selectedTabViewItemIndex = 1
        #expect(window.title == "Plugins")
    }

    @Test func isAsWideAsSettingsAndAsTallAsItsPane() throws {
        let low = try #require(made([pane("Low")]).window), tall = try #require(made([pane("Tall", rows: 6)]).window)
        for window in [low, tall] {
            window.layoutIfNeeded()
            #expect(window.contentLayoutRect.width == SettingsWindow.width)
        }
        #expect(tall.contentLayoutRect.height > low.contentLayoutRect.height + 100)
        #expect(!low.styleMask.contains(.resizable) && !low.styleMask.contains(.miniaturizable))
    }

    @Test func looksAgainWhenTheUserTurnsToItAndLeavesWhenItCloses() throws {
        let settings = made([pane("General")]), window = try #require(settings.window)
        #expect(calls.looks == 0)
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
        #expect(calls.looks == 1 && calls.leaves == 0 && calls.closes == 0)
        window.close()
        #expect(calls.leaves == 1 && calls.closes == 1)
        settings.prepare()
        #expect(settings.window === window) // the same one the next time
    }
}
