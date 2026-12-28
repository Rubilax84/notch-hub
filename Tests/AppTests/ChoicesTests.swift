import AgentsFeature
import Core
import Foundation
import HubKit
@testable import NotchHub
import NotchShell
import SwiftUI
import Testing
import TestSupport

@MainActor
struct AnsweringGateTests {
    private actor Log {
        var orders: [Bool] = []
        func add(_ order: Bool) async {
            try? await Task.sleep(for: .milliseconds(5)) // slower than whoever gives the orders
            orders.append(order)
        }
    }

    private let log = Log()

    private func open() -> AnsweringGate {
        let gate = AnsweringGate { [log] in await log.add($0) }
        for need in [AnsweringGate.Need.wanted, .drawn, .shown] { gate.set(need, true) }
        return gate
    }

    @Test func opensOnlyWhenNothingIsMissing() async {
        let gate = AnsweringGate { [log] in await log.add($0) }
        gate.set(.wanted, true)
        gate.set(.shown, true)
        try? await Task.sleep(for: .milliseconds(30))
        #expect(await log.orders.isEmpty)
        gate.set(.drawn, true)
        #expect(await eventually { await log.orders == [true] })
    }

    @Test func shutsWhileTheMainThreadIsBusy() {
        let done = DispatchSemaphore(value: 0)
        let gate = AnsweringGate { if !$0 { done.signal() } }
        for need in [AnsweringGate.Need.wanted, .drawn, .shown] { gate.set(need, true) }
        gate.set(.awake, false)
        #expect(done.wait(timeout: .now() + 5) == .success)
    }

    @Test(arguments: AnsweringGate.Need.allCases)
    func shutsAsSoonAsAnyOfThemIsMissing(need: AnsweringGate.Need) async {
        let gate = open()
        gate.set(need, false)
        gate.set(need, false) // told twice, done once
        gate.set(need, true)
        #expect(await eventually { await log.orders == [true, false, true] }) // in order, and none left out
    }
}

@MainActor
struct PreferencesTests {
    private final class Shelf {
        let name = "NotchHubTests-" + UUID().uuidString
        let defaults: UserDefaults
        init() { defaults = UserDefaults(suiteName: name)! }
        deinit { UserDefaults.standard.removePersistentDomain(forName: name) }
    }
    private let shelf = Shelf()

    @Test func beginsWithTheUsual() {
        let preferences = Preferences(shelf.defaults)
        #expect(preferences.answers && !preferences.showsBackground && preferences.capsule == .whenBusy && preferences.pluginsOff.isEmpty)
    }

    @Test func remembersWhatWasChosen() {
        let first = Preferences(shelf.defaults)
        (first.answers, first.showsBackground, first.capsule, first.pluginsOff) = (false, true, .whenNeeded, ["code", "one of tomorrow"])
        let second = Preferences(shelf.defaults)
        #expect(!second.answers && second.showsBackground && second.capsule == .whenNeeded && second.pluginsOff == ["code", "one of tomorrow"])
    }

    @Test func whatMakesNoSenseIsTheUsual() {
        for key in ["answersFromNotch", "showsBackgroundSessions", "capsule", "pluginsOff"] { shelf.defaults.set(["a": 1], forKey: key) }
        let preferences = Preferences(shelf.defaults)
        #expect(preferences.answers && !preferences.showsBackground && preferences.capsule == .whenBusy && preferences.pluginsOff.isEmpty)
        shelf.defaults.set("sideways", forKey: "capsule")
        #expect(Preferences(shelf.defaults).capsule == .whenBusy)
    }

    private func plugin(_ id: String, _ log: @escaping (String) -> Void) -> Plugin {
        Plugin(id: id, name: id, symbol: "cpu", color: .blue, summary: "", make: {
            log("make \(id)")
            return HubModule(id: .init(id), name: id, changes: ModuleChanges(), run: {})
        }, willEnd: { log("end \(id)") })
    }

    @Test func aPluginThatIsOffIsNotMade() {
        let preferences = Preferences(shelf.defaults)
        preferences.pluginsOff = ["b"]
        var log: [String] = []
        let all = ["a", "b", "c"].map { plugin($0) { log.append($0) } }, plugins = Plugins(all, preferences)
        plugins.onChange = { log.append($0.map(\.name).joined()) }
        #expect(log == ["make a", "make c"] && plugins.modules.map(\.name) == ["a", "c"])
        plugins.turn(all[1], on: true)
        #expect(log.suffix(2) == ["make b", "abc"] && plugins.isOn("b") && preferences.pluginsOff.isEmpty) // in its old place
        plugins.turn(all[0], on: false)
        #expect(log.suffix(2) == ["end a", "bc"] && !plugins.isOn("a") && preferences.pluginsOff == ["a"]) // told before it is gone
        let count = log.count
        plugins.turn(all[0], on: false)
        #expect(log.count == count)
        plugins.turn(all[0], on: true)
        #expect(log.suffix(2) == ["make a", "abc"]) // anew
    }

    @Test func theSwitchForAnswersIsKeptAndObeyed() async {
        let preferences = Preferences(shelf.defaults), orders = Orders()
        preferences.answers = false
        let gate = AnsweringGate { await orders.add($0) }
        gate.set(.drawn, true)
        gate.set(.shown, true)
        let answering = Answering(preferences, gate: gate, hasFailed: false)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(await orders.all.isEmpty && !answering.isOn)
        answering.turn(on: true)
        #expect(await eventually { await orders.all == [true] })
        answering.turn(on: false)
        #expect(await eventually { await orders.all == [true, false] })
        #expect(!answering.isOn && !Preferences(shelf.defaults).answers)
    }
    private actor Orders { var all: [Bool] = []; func add(_ order: Bool) { all.append(order) } }

    /// The ids are what the settings remember, so each module has to be the one it is called.
    @Test func everyPluginMakesTheModuleOfItsName() {
        let plugins = [Plugin].all(engine: RequestEngine(), isAnsweringOff: false, Preferences(shelf.defaults))
        #expect(plugins.map(\.id) == ["agents", "load", "limits", "code", "envai"])
        for plugin in plugins {
            let module = plugin.make()
            #expect(module.id.value == plugin.id && module.name == plugin.name)
            #expect(NSImage(systemSymbolName: plugin.symbol, accessibilityDescription: nil) != nil && !plugin.summary.isEmpty)
        }
    }
}
