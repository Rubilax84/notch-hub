import AppKit
import SwiftUI
import Testing
@testable import NotchShell

/// Against the real window server: hiding a layer takes away exactly what is held in it.
@MainActor
@Suite(.serialized)
struct ScreenLayerTests {
    private func panel(in layer: ScreenLayer?) -> NotchPanel {
        let panel = NotchPanel(content: Color.clear, layer: layer)
        panel.setFrame(CGRect(x: 40, y: 40, width: 2, height: 2), display: true)
        panel.orderFrontRegardless()
        return panel
    }

    /// The window server answers a moment later.
    private func isOnScreen(_ window: NSWindow, becomes wanted: Bool) async throws -> Bool {
        for _ in 0..<40 {
            let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as? [[String: Any]] ?? []
            if windows.contains(where: { $0[kCGWindowNumber as String] as? Int == window.windowNumber }) == wanted { return true }
            try await Task.sleep(for: .milliseconds(25))
        }
        return false
    }

    @Test func aPanelIsHeldAndStaysHeldWhenMovedAndShownAgain() async throws {
        let layer = try #require(ScreenLayer())
        let panel = panel(in: layer)
        defer { panel.orderOut(nil); layer.destroy() }
        #expect(try await isOnScreen(panel, becomes: true))
        panel.setFrame(CGRect(x: 60, y: 40, width: 4, height: 4), display: true)
        panel.orderOut(nil)
        #expect(try await isOnScreen(panel, becomes: false))
        panel.orderFrontRegardless()
        #expect(try await isOnScreen(panel, becomes: true))
        layer.hide()
        #expect(try await isOnScreen(panel, becomes: false))
        layer.show()
        #expect(try await isOnScreen(panel, becomes: true))
    }

    @Test func aLostLayerGivesItsPanelBack() async throws {
        let layer = try #require(ScreenLayer())
        let panel = panel(in: layer)
        defer { panel.orderOut(nil) }
        layer.hide()
        #expect(try await isOnScreen(panel, becomes: false))
        layer.destroy()
        #expect(try await isOnScreen(panel, becomes: true))
    }

    @Test func withoutTheFunctionsThePanelIsAnOrdinaryOne() async throws {
        #expect(ScreenLayer(library: "/nowhere") == nil)
        #expect(ScreenLayer(library: "/usr/lib/libobjc.A.dylib") == nil)
        let panel = panel(in: nil)
        defer { panel.orderOut(nil) }
        #expect(try await isOnScreen(panel, becomes: true))
        #expect(panel.collectionBehavior.contains([.canJoinAllSpaces, .stationary]))
    }

    @Test func staysBelowTheLockScreen() { #expect((1..<200).contains(ScreenLayer.level)) }
}
