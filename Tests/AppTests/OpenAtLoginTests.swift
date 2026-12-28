import Foundation
@testable import NotchHub
import Testing

@MainActor
struct OpenAtLoginTests {
    /// macOS, as far as the switch sees it. Nothing is registered on the Mac of the test.
    private final class Item: LoginItem {
        var isEnabled = false
        var obeys = true
        var fails = false
        var calls: [String] = []
        func enable() throws { try answer("enable", true) }
        func disable() throws { try answer("disable", false) }
        func openSettings() { calls.append("settings") }
        private func answer(_ call: String, _ state: Bool) throws {
            calls.append(call)
            if obeys { isEnabled = state }
            if fails { throw CocoaError(.featureUnsupported) }
        }
    }

    @Test func isOffAndAsksNothingUntilTheUserTurnsItOn() {
        let item = Item(), login = OpenAtLogin(item)
        #expect(!login.isOn && item.calls.isEmpty)
        login.refresh()
        #expect(!login.isOn && item.calls.isEmpty)
    }

    @Test func turnsOnAndOff() {
        let item = Item(), login = OpenAtLogin(item)
        login.turn(on: true)
        #expect(login.isOn && item.isEnabled)
        login.turn(on: false)
        #expect(!login.isOn && !item.isEnabled)
        #expect(item.calls == ["enable", "disable"])
    }

    @Test func followsWhatWasChangedInSystemSettings() {
        let item = Item(), login = OpenAtLogin(item)
        item.isEnabled = true
        login.refresh()
        #expect(login.isOn)
        item.isEnabled = false
        login.refresh()
        #expect(!login.isOn && item.calls.isEmpty)
    }

    /// macOS may throw, or say nothing and wait for the user's consent.
    @Test(arguments: [true, false], [true, false])
    func leadsToSystemSettingsWhenMacOSDoesNotDoAsAsked(on: Bool, fails: Bool) {
        let item = Item(), login = OpenAtLogin(item)
        (item.isEnabled, item.obeys, item.fails) = (!on, false, fails)
        login.turn(on: on)
        #expect(login.isOn == !on) // the switch shows what is true, not what was asked
        #expect(item.calls == [on ? "enable" : "disable", "settings"])
    }

    /// As when it was on already, and the menu had not heard of it.
    @Test func anErrorIsNothingWhenTheStateIsAsAsked() {
        let item = Item(), login = OpenAtLogin(item)
        item.fails = true
        login.turn(on: true)
        #expect(login.isOn && item.calls == ["enable"])
    }
}
