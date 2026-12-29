import AppKit
@testable import HubKit
import HubStyle
import KeepAwake
@testable import LoadFeature
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

@MainActor
struct AwakeWordsTests {
    private let words = FakeWork().words

    @Test func eachChoiceHasItsName() {
        #expect(AwakeChoice.allCases.map { $0.title(words) } == ["Off", "While Printers Print", "Always"])
    }

    @Test func besideTheNameStandsWhatHasComeOfIt() {
        #expect(AwakeState.free(nil).words(words) == nil)
        for cause in [AwakeState.Cause.always, .work] { #expect(AwakeState.held(cause).words(words) == "Awake now") }
        #expect(AwakeState.free(.nothingWorks).words(words) == "No printer prints" && AwakeState.free(.untold).words(words) == "Needs a printer")
        #expect(AwakeState.free(.lowBattery).words(words) == "Battery low, paused until plugged in")
        #expect(AwakeState.free(.refused).words(words) == "macOS does not allow it now")
    }

    @Test func wordsCanBeReadOnItsTile() {
        #expect(Contrast.least(Palette.cyan, on: AwakeTile.tint) >= Contrast.enough && Contrast.leastQuiet(on: AwakeTile.tint) >= Contrast.enough)
        for name in [AwakeTile.symbol, "cup.and.saucer"] { #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil) }
    }
}

/// The choice in the real shell, outside of every display.
@MainActor @Suite(.serialized)
struct AwakeViewTests {
    private let screen = Screen(id: 9, frame: CGRect(x: -20000, y: -20000, width: 1512, height: 982), camera: .notch(CGRect(x: -19336.5, y: -19050, width: 185, height: 32)))

    @Test func theTileTellsOnlyWhatIsReallySo() async throws {
        let bench = Bench()
        bench.choice = .whileWorking
        let shell = bench.shell(Surroundings(screens: { [screen] }, pointer: { .zero }, announce: { _ in }))
        shell.arrange()
        defer { shell.surfaces.values.forEach { $0.remove() } }
        let surface = try #require(shell.surfaces[9]), panel = try #require(surface.panel)
        surface.handle(.clicked)
        #expect(await eventually { bench.awake.state == .free(.nothingWorks) })
        func tile() -> String? { AccessibleTree(panel).words.first { $0.hasPrefix("Mac") } }
        #expect(await eventually { tile() != nil })
        #expect(tile()?.contains("Kept awake") == false, "it is chosen and not in force")
        bench.work.say(true)
        #expect(await eventually { tile()?.hasSuffix("Kept awake") == true })
        bench.power.say(onMains: false, 10)
        #expect(await eventually { tile()?.contains("Kept awake") == false })
        #expect(bench.module.glance() == nil && bench.module.happenings().isEmpty, "nothing of it is beside the camera")
    }

    @Test func thePageHasTheChoiceAndItsHeightStandsStill() async throws {
        let bench = Bench()
        let shell = bench.shell(Surroundings(screens: { [screen] }, pointer: { .zero }, announce: { _ in }))
        shell.arrange()
        defer { shell.surfaces.values.forEach { $0.remove() } }
        let surface = try #require(shell.surfaces[9]), panel = try #require(surface.panel)
        surface.handle(.clicked)
        func says(_ words: String) -> Bool { AccessibleTree(panel).words.contains(words) }
        #expect(await eventually { AccessibleTree(panel).elements.contains { ($0.value(forKey: "accessibilityLabel") as? String)?.hasPrefix("Mac") == true } })
        AccessibleTree(panel).elements.first { ($0.value(forKey: "accessibilityRole") as? String) == "AXButton" && ($0.value(forKey: "accessibilityLabel") as? String)?.hasPrefix("Mac") == true }?
            .perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
        #expect(await eventually { says(AwakeTile.limit) })
        try await Task.sleep(for: .milliseconds(600))
        #expect(!says("Awake now"))
        let height = surface.model.drawnSize.height
        bench.awake.choice = .always
        #expect(await eventually { says("Awake now") })
        #expect(bench.choice == .always)
        bench.power.say(onMains: false, 10)
        #expect(await eventually { says("Battery low, paused until plugged in") && says(AwakeTile.limit) })
        try await Task.sleep(for: .milliseconds(400))
        #expect(surface.model.drawnSize.height == height)
    }

    /// By the action of the control. A click or a press on a control of the system stops the main run loop once it is over: an app runs on, the
    /// process of the tests ends in the middle, and calls that a success.
    @Test func theControlChooses() async throws {
        let bench = Bench()
        let shell = bench.shell(Surroundings(screens: { [screen] }, pointer: { .zero }, announce: { _ in }))
        shell.arrange()
        defer { shell.surfaces.values.forEach { $0.remove() } }
        let surface = try #require(shell.surfaces[9]), panel = try #require(surface.panel)
        surface.handle(.clicked)
        func element(_ role: String, _ words: String) -> NSObject? {
            AccessibleTree(panel).elements.first { element in
                (element.value(forKey: "accessibilityRole") as? String) == role
                    && ["accessibilityLabel", "accessibilityTitle"].contains { (element.value(forKey: $0) as? String)?.hasPrefix(words) == true }
            }
        }
        #expect(await eventually { element("AXButton", "Mac") != nil })
        element("AXButton", "Mac")?.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
        #expect(await eventually { element("AXRadioButton", "Always") != nil })
        #expect(element("AXRadioGroup", "Keep Mac Awake") != nil && element("AXRadioButton", "While Printers Print") != nil)
        func below(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(below) }
        let control = try #require(panel.contentView.map(below)?.lazy.compactMap { $0 as? NSSegmentedControl }.first)
        #expect(control.selectedSegment == 0 && (0..<control.segmentCount).map { control.label(forSegment: $0) } == ["Off", "While Printers Print", "Always"])
        control.selectedSegment = 2
        #expect(control.sendAction(control.action, to: control.target))
        #expect(await eventually { bench.choice == .always && bench.blocker.standing.count == 1 })
    }

    /// Nothing may keep the Mac awake that the user cannot see and stop.
    @Test func aPluginThatIsTurnedOffLetsTheMacSleep() async {
        let bench = Bench()
        bench.choice = .always
        let hub = ModuleHub([bench.module])
        hub.start { _ in }
        #expect(await eventually { bench.blocker.standing.count == 1 })
        hub.set([])
        #expect(await eventually { bench.blocker.standing.isEmpty })
        #expect(bench.choice == .always, "it is still what the user wants once the plugin is back")
    }
}
