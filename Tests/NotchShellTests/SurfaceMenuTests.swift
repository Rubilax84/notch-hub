import AppKit
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

@MainActor @Suite(.timeLimit(.minutes(1)))
struct SurfaceMenuTests {
    private let screen = Screen(id: 1, frame: CGRect(x: -20000, y: -20000, width: 1512, height: 982), camera: .notch(CGRect(x: -19336.5, y: -19050, width: 185, height: 32)))

    private func shell(_ commands: [MenuCommand]) -> NotchShell<Text> {
        let surroundings = Surroundings(screens: { [screen] }, pointer: { .zero }, announce: { _ in })
        let shell = NotchShell(signal: .quiet, commands: commands, surroundings: surroundings, onClose: {}) { _, _ in Text("page") }
        shell.arrange()
        return shell
    }

    /// The menu of a right click, as AppKit would show it. A line between the parts is "-".
    @Test(arguments: [true, false])
    func commandsStandInTheMenuOfTheHub(hasCommand: Bool) async throws {
        let shell = shell(hasCommand ? [MenuCommand("Lamp") {}] : []), surface = try #require(shell.surfaces[1])
        defer { surface.remove() }
        let panel = try #require(surface.panel), view = try #require(panel.contentView)
        func titles() -> [String] {
            let middle = CGPoint(x: view.bounds.midX, y: view.isFlipped ? 10 : view.bounds.maxY - 10)
            guard let event = NSEvent.mouseEvent(
                with: .rightMouseDown, location: view.convert(middle, to: nil), modifierFlags: [], timestamp: 0,
                windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ), let menu = (view.hitTest(view.superview?.convert(middle, from: view) ?? middle) ?? view).menu(for: event) else { return [] }
            menu.delegate?.menuNeedsUpdate?(menu)
            return menu.items.map { $0.isSeparatorItem ? "-" : $0.title }
        }
        let expected = hasCommand ? ["Lamp", "-", "Quit Notch Hub"] : ["Quit Notch Hub"]
        #expect(await eventually { titles() == expected }, "\(titles())")
    }

    /// Otherwise what it opens would stand behind the hub. A request stays: it has to be dealt with.
    @Test(arguments: [true, false])
    func aCommandClosesTheHubAndRuns(isAttending: Bool) throws {
        var runs = 0
        let shell = shell([MenuCommand("Lamp") { runs += 1 }]), surface = try #require(shell.surfaces[1])
        defer { surface.remove() }
        surface.handle(.clicked)
        if isAttending { surface.handle(.called) }
        surface.commands[0].action()
        #expect(runs == 1 && surface.model.mode == NotchMode(overview: .closed, isAttending: isAttending))
    }

    /// The hub hides when its settings close, to give the keyboard back.
    @Test func staysSeenWhileTheAppIsHidden() throws {
        let surface = try #require(shell([]).surfaces[1])
        defer { surface.remove() }
        #expect(surface.panel?.canHide == false)
    }
}
