import AppKit
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

@MainActor @Suite(.timeLimit(.minutes(1)))
struct SurfaceMenuTests {
    @MainActor @Observable
    fileprivate final class Lamp: MenuSwitch {
        let title: String
        private(set) var isOn = false
        @ObservationIgnored var truth = false
        @ObservationIgnored var looks = 0
        init(_ title: String) { self.title = title }
        func turn(on: Bool) { (truth, isOn) = (on, on) }
        func refresh() { (looks, isOn) = (looks + 1, truth) }
    }

    private let screen = Screen(id: 1, frame: CGRect(x: -20000, y: -20000, width: 1512, height: 982), camera: .notch(CGRect(x: -19336.5, y: -19050, width: 185, height: 32)))

    private func shell(_ switches: [any MenuSwitch]) -> NotchShell<Text> {
        let surroundings = Surroundings(screens: { [screen] }, pointer: { .zero }, announce: { _ in })
        let shell = NotchShell(signal: .quiet, switches: switches, surroundings: surroundings, onClose: {}) { _, _ in Text("page") }
        shell.arrange()
        return shell
    }

    private func panel(_ switches: [any MenuSwitch]) -> NSPanel {
        let panel = NSPanel(contentRect: CGRect(x: -20000, y: -20000, width: 300, height: 200), styleMask: .borderless, backing: .buffered, defer: false)
        panel.contentView = NSHostingView(rootView: VStack { SurfaceMenu(switches: switches) })
        return panel
    }

    private func box(_ panel: NSPanel) -> NSObject? {
        AccessibleTree(panel).elements.first { $0.value(forKey: "accessibilityRole") as? String == "AXCheckBox" }
    }

    @Test func looksAtTheTruthBeforeTheMenuCanBeReached() throws {
        let lamp = Lamp("Lamp"), shell = shell([lamp]), surface = try #require(shell.surfaces[1])
        defer { surface.remove() }
        #expect(lamp.looks == 0) // nothing is asked while the hub is closed
        lamp.truth = true
        surface.handle(.pointerRested)
        #expect(lamp.looks == 1 && lamp.isOn)
        surface.handle(.clicked) // stays open: not asked again
        #expect(surface.model.mode.isOpen && lamp.looks == 1)
        surface.handle(.clickedElsewhere)
        #expect(!surface.model.mode.isOpen && lamp.looks == 1)
        surface.pointer(isInside: true) // a right click may come before the hub opens
        #expect(!surface.model.mode.isOpen && lamp.looks == 2)
        surface.pointer(isInside: false)
        #expect(lamp.looks == 2)
        surface.handle(.clicked)
        #expect(lamp.looks == 3)
        surface.pointer(isInside: true) // it is open already
        #expect(lamp.looks == 3)
    }

    @Test func aSwitchIsTurnedAndShowsWhatIsTrue() async throws {
        let lamp = Lamp("Lamp"), panel = panel([lamp])
        #expect(await eventually { box(panel) != nil })
        #expect(AccessibleTree(panel).button("Quit Notch Hub") != nil)
        for wanted in [true, false] {
            box(panel)?.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
            #expect(await eventually { lamp.isOn == wanted && (box(panel)?.value(forKey: "accessibilityValue") as? Int) == (wanted ? 1 : 0) })
        }
    }

    /// The menu of a right click, as AppKit would show it. A line between the parts is "-".
    @Test(arguments: [true, false])
    func theSwitchesStandInTheMenuOfTheHub(hasSwitch: Bool) async throws {
        let shell = shell(hasSwitch ? [Lamp("Lamp")] : []), surface = try #require(shell.surfaces[1])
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
        let expected = hasSwitch ? ["Lamp", "-", "Quit Notch Hub"] : ["Quit Notch Hub"]
        #expect(await eventually { titles() == expected }, "\(titles())")
    }
}
