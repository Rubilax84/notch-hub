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

    func mouse(_ type: NSEvent.EventType, at point: CGPoint, in panel: NSPanel) {
        let event = NSEvent.mouseEvent(
            with: type, location: panel.convertPoint(fromScreen: point), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
        )
        event.map(panel.sendEvent)
    }

    func middle(of title: String, in panel: NSPanel) throws -> CGPoint {
        let element = try #require(button(title, in: panel), "no button \(title)")
        let frame = try #require(element.value(forKey: "accessibilityFrame") as? NSValue).rectValue
        return CGPoint(x: frame.midX, y: frame.midY)
    }

    func click(_ title: String, in panel: NSPanel) async throws {
        _ = await eventually { button(title, in: panel) != nil }
        let point = try middle(of: title, in: panel)
        mouse(.leftMouseDown, at: point, in: panel)
        try await Task.sleep(for: .milliseconds(60))
        mouse(.leftMouseUp, at: point, in: panel)
        try await Task.sleep(for: .milliseconds(60))
    }
}
