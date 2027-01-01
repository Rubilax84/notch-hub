@testable import AgentsFeature
import AppKit
import Core
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

/// A card in the real shell and window, on a display that is not there, and a mouse for it.
@MainActor
final class CardStage {
    final class World {
        var screens = [Screen(id: 9, frame: CGRect(x: -20000, y: -20000, width: 1512, height: 982), camera: .notch(CardStage.notch))]
    }
    nonisolated static let notch = CGRect(x: -19336.5, y: -19050, width: 185, height: 32)
    let world = World()
    let desk = Desk()

    func shell(reduceMotion: Bool = false, open: @escaping (Session) -> Bool = { _ in true }) -> NotchShell<AnyView> {
        let centre = CGPoint(x: world.screens[0].frame.midX, y: world.screens[0].frame.midY)
        let shell = desk.shell(Surroundings(screens: { [world] in world.screens }, pointer: { centre }, announce: { _ in }), reduceMotion: reduceMotion, open: open)
        shell.arrange()
        return shell
    }

    func panel(_ shell: NotchShell<AnyView>, _ id: Screen.ID = 9) throws -> NotchPanel { try #require(shell.surfaces[id]?.panel) }
    func settle() async throws { try await Task.sleep(for: .milliseconds(900)) }
    func end(_ shell: NotchShell<AnyView>) { shell.surfaces.values.forEach { $0.remove() } }

    func button(_ title: String, in panel: NSPanel) -> NSObject? { AccessibleTree(panel).button(title) }
    func isOn(_ title: String, in panel: NSPanel) -> Bool? { button(title, in: panel)?.value(forKey: "accessibilityEnabled") as? Bool }

    func middle(of title: String, in panel: NSPanel) throws -> CGPoint {
        let element = try #require(button(title, in: panel), "no button \(title)")
        let frame = try #require(element.value(forKey: "accessibilityFrame") as? NSValue).rectValue
        return CGPoint(x: frame.midX, y: frame.midY)
    }

    func click(_ title: String, in panel: NSPanel) async throws {
        _ = await eventually { button(title, in: panel) != nil }
        try await Mouse.click(at: middle(of: title, in: panel), in: panel)
    }

    /// As VoiceOver does it, as soon as it can. Nothing comes between the end of the pause and the press: a card that is laid out late, on a busy Mac,
    /// makes its buttons dead anew, and the time of the desk stands still.
    func press(_ title: String, in panel: NSPanel) async {
        #expect(await eventually { isOn(title, in: panel) == true }, "no button \(title)")
        let element = button(title, in: panel)
        desk.pass()
        element?.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
    }
}

extension Desk {
    /// What it takes to make the card in front, once more in a view of its own, where all of it is made at one stroke.
    func millionsOfInstructionsForTheCard() throws -> UInt64 {
        try #require(Effort.instructions {
            let card = RequestCardView(store: store, sessions: sessions) { _ in true }.frame(width: SurfaceLayout.openWidth)
            let view = NSHostingView(rootView: card)
            view.frame.size = view.fittingSize
            view.layoutSubtreeIfNeeded()
            if let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) { view.cacheDisplay(in: view.bounds, to: bitmap) }
        }) / 1_000_000
    }
}
