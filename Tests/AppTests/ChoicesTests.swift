import Activities
import AgentLink
import AgentsFeature
import Core
import Foundation
@testable import HubKit
import KeepAwake
import LinkFeature
@testable import NotchHub
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport
import Transport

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
    private let shelf: ScratchSettings
    init() throws { shelf = try ScratchSettings() }

    @Test func theSettingsOfATestGoWithIt() throws {
        var settings: ScratchSettings? = try ScratchSettings()
        let file = try #require(settings?.file)
        Preferences(settings!.defaults).showsIdle = true
        settings!.defaults.synchronize()
        #expect(FileManager.default.fileExists(atPath: file.path) && Preferences(settings!.defaults).showsIdle)
        settings = nil
        #expect(!FileManager.default.fileExists(atPath: file.deletingLastPathComponent().path))
    }

    @Test func beginsWithTheUsual() {
        let preferences = Preferences(shelf.defaults)
        #expect(preferences.answers && !preferences.showsBackground && !preferences.showsIdle && preferences.capsule == .whenBusy && preferences.pluginsOff.isEmpty && preferences.offersOff.isEmpty)
        #expect(preferences.keepAwake == .off && preferences.lightsUp && preferences.glowsForLoad && preferences.afterPlan == .asked)
    }

    @Test(arguments: AwakeChoice.allCases)
    func whetherTheMacIsKeptAwakeHoldsAfterANewStart(choice: AwakeChoice) {
        Preferences(shelf.defaults).keepAwake = choice
        #expect(Preferences(shelf.defaults).keepAwake == choice)
    }

    @Test func theCardsFollowWhatIsChosen() async {
        let preferences = Preferences(shelf.defaults), store = RequestStore(broker: RequestBroker()) {}
        preferences.afterPlan = .before
        let following = Task { await store.follow(preferences) }
        #expect(await eventually { store.afterPlan == .asBefore })
        preferences.afterPlan = .auto
        #expect(await eventually { store.afterPlan == .always(.auto) })
        following.cancel()
    }

    @Test(arguments: [(AfterPlan.asked, .asked), (.before, .asBefore), (.manual, .always(.manual)), (.auto, .always(.auto))] as [(AfterPlan, PlanRule)])
    func howAPlanGoesOnHoldsAfterANewStart(choice: AfterPlan, rule: PlanRule) {
        Preferences(shelf.defaults).afterPlan = choice
        #expect(Preferences(shelf.defaults).afterPlan == choice && choice.rule == rule)
    }

    @Test func remembersWhatWasChosen() {
        let first = Preferences(shelf.defaults)
        (first.answers, first.showsBackground, first.showsIdle, first.capsule, first.pluginsOff) = (false, true, true, .whenNeeded, ["code", "one of tomorrow"])
        first.offersOff = ["codex"]
        (first.lightsUp, first.glowsForLoad) = (false, false)
        let second = Preferences(shelf.defaults)
        #expect(!second.answers && second.showsBackground && second.showsIdle && second.capsule == .whenNeeded && second.pluginsOff == ["code", "one of tomorrow"] && second.offersOff == ["codex"] && !second.lightsUp && !second.glowsForLoad)
    }

    @Test func remembersWhatWasPutAway() {
        let first = Preferences(shelf.defaults), now = Date(timeIntervalSince1970: 1_798_391_700)
        first.putAway(for: "code").put("GitHub acme/rocket #1", "changes requested", since: now, at: now)
        first.putAway(for: "envai").put("a", "in quarantine", at: now)
        let second = Preferences(shelf.defaults)
        #expect(second.putAway(for: "code").has("GitHub acme/rocket #1", "changes requested", since: now) && !second.putAway(for: "envai").has("GitHub acme/rocket #1", "changes requested"))
        #expect(second.putAway(for: "envai").has("a", "in quarantine"))
    }

    @Test func whatTheNotchHasLitUpForIsKeptAndIsNoChoice() {
        let preferences = Preferences(shelf.defaults)
        var novelty = preferences.novelty
        let waits = Happening("agents waiting Checkout tests", .waiting, .orange)
        #expect(novelty.take([waits], isSeen: false).toShow != nil)
        let kept = shelf.defaults.stringArray(forKey: "told") ?? []
        #expect(kept.count == 1 && !kept[0].contains("Checkout") && Preferences(shelf.defaults).isUntouched)
        var next = Preferences(shelf.defaults).novelty
        #expect(next.take([waits], isSeen: false).toShow == nil)
    }

    @Test func whatHasEndedAndWhatOfItWasPutAwayIsKeptAndIsNoChoice() {
        func session(_ name: String, _ activity: Session.Activity) -> Session {
            Session(id: SessionID(source: .test, value: name), name: name, folder: URL(filePath: "/work"), activity: activity, since: Date(timeIntervalSince1970: activity == .idle ? 1_798_391_700.25 : 1_798_391_000), processID: 1)
        }
        let first = Preferences(shelf.defaults)
        var tracker = SessionTracker(marks: first.turnMarks)
        for activity in [Session.Activity.working, .idle] { tracker.update([session("Checkout", activity), session("Landing", activity)]) }
        #expect(tracker.finished.isEmpty == false)
        tracker.clear(session("Landing", .idle).id, ended: session("Landing", .idle).since)
        let written = String(decoding: shelf.defaults.data(forKey: "finishedTurns") ?? Data(), as: UTF8.self)
        #expect(!written.isEmpty && !written.contains("Checkout") && !written.contains("Claude") && Preferences(shelf.defaults).isUntouched)
        var next = SessionTracker(marks: Preferences(shelf.defaults).turnMarks)
        next.update([session("Checkout", .idle), session("Landing", .idle)])
        #expect(next.finished.keys.map(\.value) == ["Checkout"])
        shelf.defaults.set("x", forKey: "finishedTurns")
        next = SessionTracker(marks: Preferences(shelf.defaults).turnMarks)
        next.update([session("Checkout", .idle)])
        #expect(next.finished.isEmpty, "what makes no sense is nothing")
    }

    /// As 0.5.1 has written them.
    @Test func theSettingsOfAnEarlierVersionAreRead() {
        for (key, value) in ["answersFromNotch": false, "showsBackgroundSessions": true, "showsIdleSessions": true, "capsule": "whenNeeded", "pluginsOff": ["code"], "offersOff": ["codex"]] as [String: Any] {
            shelf.defaults.set(value, forKey: key)
        }
        let preferences = Preferences(shelf.defaults)
        #expect(!preferences.answers && preferences.showsBackground && preferences.showsIdle && preferences.capsule == .whenNeeded && preferences.pluginsOff == ["code"] && preferences.offersOff == ["codex"])
        #expect(!preferences.isUntouched && preferences.putAway(for: "code").marks.isEmpty)
    }

    /// Nobody who comes from an earlier version is here for the first time, though they never changed a setting.
    @Test func onlyTheVeryFirstStartIsTheFirst() throws {
        let scratch = try ScratchFolder(), new = SocketFolder(scratch.file("new")), old = SocketFolder(scratch.url)
        #expect(FirstStart(Preferences(shelf.defaults), new).isNow && !FirstStart(Preferences(shelf.defaults), old).isNow)
        let preferences = Preferences(shelf.defaults)
        preferences.showsIdle = true
        #expect(preferences.isUntouched && !Preferences(shelf.defaults).isUntouched && !FirstStart(Preferences(shelf.defaults), new).isNow)
        for key in ["answersFromNotch", "showsBackgroundSessions", "capsule", "pluginsOff", "offersOff", "servers", "putAway", "keepAwake", "lightsUp", "glowsForLoad", "afterPlan", "speaks", "voiceMuted", "voiceSaysNames", "voiceTopics"] {
            let other = try ScratchSettings()
            other.defaults.set("x", forKey: key)
            #expect(!Preferences(other.defaults).isUntouched, "\(key)")
        }
        let engine = RequestEngine()
        try engine.start(in: new)
        engine.stop()
        #expect(!FirstStart(Preferences(try ScratchSettings().defaults), new).isNow, "the start itself leaves the folder behind")
    }

    @Test func whatMakesNoSenseIsTheUsual() {
        for key in ["answersFromNotch", "showsBackgroundSessions", "showsIdleSessions", "capsule", "pluginsOff", "offersOff", "putAway", "keepAwake", "lightsUp", "glowsForLoad", "afterPlan"] { shelf.defaults.set(["a": 1], forKey: key) }
        let preferences = Preferences(shelf.defaults)
        #expect(preferences.answers && !preferences.showsBackground && !preferences.showsIdle && preferences.capsule == .whenBusy && preferences.pluginsOff.isEmpty && preferences.offersOff.isEmpty)
        #expect(preferences.putAway(for: "code").marks.isEmpty && preferences.lightsUp && preferences.glowsForLoad)
        for key in ["capsule", "keepAwake", "afterPlan"] { shelf.defaults.set("sideways", forKey: key) }
        #expect(preferences.keepAwake == .off && Preferences(shelf.defaults).capsule == .whenBusy && Preferences(shelf.defaults).keepAwake == .off && Preferences(shelf.defaults).afterPlan == .asked)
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

    /// A switch that is on and does nothing says what is missing; one that is off needs nothing.
    @Test func aPluginThatIsOnTellsWhatItLacks() {
        var lack: String? = "Needs a cat."
        let plugin = Plugin(id: "a", name: "a", symbol: "cpu", color: .blue, summary: "Mice.") { HubModule(id: .init("a"), name: "a", changes: ModuleChanges(), run: {}, lack: { lack }) }
        let plugins = Plugins([plugin], Preferences(shelf.defaults))
        #expect(plugins.summary(of: plugin) == "Needs a cat.")
        plugins.turn(plugin, on: false)
        #expect(plugins.summary(of: plugin) == "Mice.")
        plugins.turn(plugin, on: true)
        lack = nil
        #expect(plugins.summary(of: plugin) == "Mice.")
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

    @Test func anAgentIsOfferedOnlyWhereItsRequestsWouldBeShown() async {
        struct One: AgentLinker {
            func logins() async -> [AgentLogin] { [AgentLogin(id: "usual", name: nil, isLinked: false)] }
            func absence() -> AgentAbsence { .missing }
            func link(_ id: String) async -> Bool { true }
            func unlink(_ id: String) async -> Bool { true }
        }
        let preferences = Preferences(shelf.defaults), store = LinkStore(One())
        let agents = plugin("agents") { _ in }, plugins = Plugins([agents], preferences)
        let offer = AgentConnection(id: "one", words: .claude, store: store).offer(plugins, preferences)
        await store.look()
        #expect(offer.glance() != nil)
        preferences.answers = false
        #expect(offer.glance() == nil)
        preferences.answers = true
        plugins.turn(agents, on: false)
        #expect(offer.glance() == nil)
        plugins.turn(agents, on: true)
        preferences.offersOff = ["another"]
        #expect(offer.glance() != nil)
        preferences.offersOff = ["one"]
        #expect(offer.glance() == nil)
        #expect(AgentConnection(id: "one", words: .claude, store: store).offer(Plugins([agents], Preferences(shelf.defaults)), Preferences(shelf.defaults)).glance() == nil, "for good")
    }

    /// The ids are what the settings remember, so each module has to be the one it is called.
    @Test func everyPluginMakesTheModuleOfItsName() {
        let plugins = [Plugin].all(engine: RequestEngine(), isAnsweringOff: false, Preferences(shelf.defaults), KnownClients(shelf.defaults), nil, RunningSessions())
        #expect(plugins.map(\.id) == ["agents", "load", "limits", "envai", "code", "programs"])
        #expect(plugins[2].summary == "How much of their limits Claude, Codex and Antigravity have used.", "the figures are what is used, not what is left")
        for plugin in plugins {
            let module = plugin.make()
            #expect(module.id.value == plugin.id && module.name == plugin.name)
            #expect(NSImage(systemSymbolName: plugin.symbol, accessibilityDescription: nil) != nil && !plugin.summary.isEmpty)
        }
    }

    @Test func whatWasSaidAboutAProgramIsKept() throws {
        let clients = KnownClients(shelf.defaults), farm = Client.signed(team: "T", identifier: "org.farm", name: "farm"), script = try #require(Client.named("Backup"))
        var changes = 0
        clients.onChange = { changes += 1 }
        #expect(clients.all.isEmpty && clients.isAllowed(farm) == nil)
        clients.set(farm, isAllowed: true)
        clients.set(script, isAllowed: false)
        #expect(clients.all.map(\.name) == ["Backup", "farm"] && changes == 0, "the hub knows already")
        let again = KnownClients(shelf.defaults)
        #expect(again.all == clients.all && again.isAllowed(farm) == true && again.isAllowed(script) == false)
        clients.turn(clients.all[1], on: false)
        #expect(clients.isAllowed(farm) == false && KnownClients(shelf.defaults).isAllowed(farm) == false && changes == 1)
        clients.set(farm, isAllowed: true)
        #expect(clients.all.count == 2)
        clients.turn(.init(id: "gone", name: "", isVerified: false, isAllowed: true), on: true)
        #expect(clients.all.count == 2 && changes == 1)
    }
}
