import AgentLink
@testable import HubKit
@testable import LinkFeature
import HubStyle
import NotchShell
import Observation
import Testing
import TestSupport

/// Answers when it is told to.
private actor Linker: AgentLinker {
    var linked: Set<String> = []
    /// With the plugin of an earlier hub.
    var old: Set<String> = []
    var works = true
    var looks = 0, clicks = 0
    private var isHeld = false
    private var ids: [String]
    private let idle: Set<String>
    /// Nobody works with the `idle` ones.
    init(_ ids: [String], linked: Set<String> = [], old: Set<String> = [], idle: Set<String> = []) {
        (self.ids, self.linked, self.old, self.idle) = (ids, linked, old, idle)
    }

    func set(works: Bool) { self.works = works }
    func set(linked: Set<String>, old: Set<String> = []) { (self.linked, self.old) = (linked, old) }
    func set(ids: [String]) { self.ids = ids }
    func hold(_ isHeld: Bool) { self.isHeld = isHeld }
    private func wait() async { while isHeld { try? await Task.sleep(for: .milliseconds(5)) } }

    func logins() async -> [AgentLogin] {
        looks += 1
        let now = ids.map { AgentLogin(id: $0, name: $0 == "usual" ? nil : $0, isLinked: linked.contains($0), isOutdated: old.contains($0), isInUse: !idle.contains($0)) }
        await wait()
        return now
    }
    nonisolated func absence() -> AgentAbsence { .silent }
    func link(_ id: String) async -> Bool { clicks += 1; await wait(); if works { linked.insert(id) }; return works }
    func unlink(_ id: String) async -> Bool { clicks += 1; await wait(); if works { linked.remove(id) }; return works }
}

@MainActor @Observable
private final class Wish { var isWanted = true; var isRefused = false }

private let words = LinkWords(agent: "Claude", gain: "Answer it here", purpose: "It asks.", afterwards: "Later", note: "Later.")

@MainActor
struct LinkTests {
    private let wish = Wish()

    private func module(_ store: LinkStore, refuse: @escaping () -> Void = {}) -> HubModule {
        .link(store, words, isWanted: { [wish] in wish.isWanted }, isRefused: { [wish] in wish.isRefused }, refuse: refuse)
    }
    private func offer(_ store: LinkStore) -> LinkOffer? { LinkOffer(store, words, isWanted: wish.isWanted, isRefused: wish.isRefused) }

    @Test func offersTheUsualLoginAndSaysHowItWent() async {
        let linker = Linker(["usual", "work"]), store = LinkStore(linker), module = module(store)
        #expect(offer(store) == nil && ModuleContract.breaches(of: module).isEmpty)
        await store.look()
        #expect(offer(store)?.state == .open && offer(store)?.detail == "Answer it here" && offer(store)?.outlook == nil && ModuleContract.breaches(of: module).isEmpty)
        await linker.hold(true)
        store.accept()
        #expect(offer(store)?.state == .working && offer(store)?.canAccept == false && module.glance() == nil)
        store.closed() // while it works: how it went is still to be told
        await linker.hold(false)
        #expect(await eventually { offer(store)?.state == .done })
        #expect(await linker.linked == ["usual"] && ModuleContract.breaches(of: module).isEmpty)
        #expect(module.section?.tiles().first?.label() == "Claude is connected, Later, Its sessions show here while they run")
        store.closed()
        #expect(offer(store) == nil)
    }

    /// It is not told to connect what is connected. All of them go together, and one that is up to date is no reason to leave the others.
    @Test func anEarlierPluginIsOfferedTheNewest() async {
        let linker = Linker(["usual", "work", "third", "none"], linked: ["third"], old: ["usual", "work"]), store = LinkStore(linker), module = module(store)
        await store.look()
        #expect(offer(store)?.title == "Update Claude Connection" && offer(store)?.consent == "Update" && offer(store)?.detail == "It is from an earlier Notch Hub")
        #expect(module.glance()?.words == "Update Claude Connection" && ModuleContract.breaches(of: module).isEmpty)
        await linker.set(works: false)
        store.accept()
        #expect(offer(store)?.title == "Updating Claude connection…")
        #expect(await eventually { store.steps == ["usual": .failed(on: true), "work": .failed(on: true)] })
        #expect(offer(store)?.title == "Update Claude Connection" && offer(store)?.consent == "Try Again")
        await linker.set(works: true)
        store.accept()
        #expect(await eventually { offer(store)?.state == .done && store.steps.isEmpty })
        #expect(await linker.linked == ["usual", "work", "third"] && offer(store)?.title == "Claude is connected")
    }

    @Test func aFirstConnectionIsNoUpdate() async {
        let store = LinkStore(Linker(["usual"]))
        await store.look()
        #expect(offer(store)?.title == "Connect Claude" && offer(store)?.consent == "Connect" && offer(store)?.isUpdate == false)
    }

    @Test func whatNobodyWorksWithIsNotOffered() async {
        let linker = Linker(["usual"], idle: ["usual"]), store = LinkStore(linker), module = module(store)
        await store.look()
        #expect(offer(store) == nil && module.glance() == nil && store.logins.map(\.isInUse) == [false])
        store.turn(store.logins[0], on: true) // the settings have it all the same
        #expect(await eventually { store.logins.map(\.isLinked) == [true] })
        store.turn(store.logins[0], on: false)
        #expect(await eventually { store.logins.map(\.isLinked) == [false] })
        #expect(offer(store) == nil)
        let second = LinkStore(Linker(["usual", "work"], idle: ["usual"])), old = LinkStore(Linker(["usual"], old: ["usual"], idle: ["usual"]))
        await second.look()
        await old.look()
        #expect(second.offered?.id == "work" && offer(old)?.isUpdate == true)
    }

    @Test func aFailureCanBeTriedAgain() async {
        let linker = Linker(["usual"]), store = LinkStore(linker)
        await store.look()
        await linker.set(works: false)
        store.accept()
        #expect(await eventually { offer(store)?.state == .failed })
        #expect(offer(store)?.canAccept == true && ModuleContract.breaches(of: module(store)).isEmpty)
        await linker.set(works: true)
        store.accept()
        #expect(await eventually { offer(store)?.state == .done })
    }

    @Test func nothingIsOfferedWhereItIsNotWanted() async {
        let store = LinkStore(Linker(["usual"]))
        await store.look()
        wish.isWanted = false
        #expect(offer(store) == nil && module(store).glance() == nil)
        let linked = LinkStore(Linker(["usual", "work"], linked: ["work"]))
        await linked.look()
        wish.isWanted = true
        #expect(offer(linked) == nil && linked.logins.count == 2) // whoever has linked one has chosen
        let none = LinkStore(nil)
        await none.look()
        none.accept()
        #expect(offer(none) == nil && none.steps.isEmpty)
    }

    @Test func theClosedNotchTellsUntilTheHubWasOpened() async {
        let store = LinkStore(Linker(["usual"])), module = module(store)
        await store.look()
        #expect(module.glance()?.urgency == .news && module.glance()?.words == "Connect Claude" && module.glance()?.note?.state == "New")
        #expect(module.happenings() == [Happening("offer", .news, Palette.blue)] && ModuleContract.breaches(of: module) == [])
        store.closed()
        #expect(module.glance() == nil && module.happenings().isEmpty && offer(store)?.state == .open) // the tile stays
    }

    @Test func aLoginIsTurnedOnAndOffInTheSettings() async {
        let linker = Linker(["usual", "work"], linked: ["usual"]), store = LinkStore(linker)
        await store.look()
        await linker.hold(true)
        store.turn(store.logins[1], on: true)
        store.turn(store.logins[1], on: false) // while it works a click does nothing
        await store.look()
        #expect(await linker.looks == 1 && store.steps == ["work": .working(on: true)])
        await linker.hold(false)
        #expect(await eventually { store.logins.map(\.isLinked) == [true, true] && store.steps.isEmpty })
        #expect(await linker.clicks == 1)
        store.turn(store.logins[0], on: false)
        store.turn(store.logins[1], on: false)
        #expect(await eventually { store.logins.map(\.isLinked) == [false, false] })
        #expect(offer(store)?.state == .open) // and not “connected”
    }

    @Test func anOlderLookDoesNotUndoANewerChange() async {
        let linker = Linker(["usual"]), store = LinkStore(linker)
        await store.look()
        await linker.hold(true)
        async let old: Void = store.look()
        #expect(await eventually { await linker.looks == 2 })
        await store.look() // one is under way
        #expect(await linker.looks == 2)
        store.turn(store.logins[0], on: true)
        await linker.hold(false)
        await old
        #expect(await eventually { store.logins[0].isLinked })
        await store.look()
        #expect(await linker.looks == 3 && store.logins[0].isLinked)
    }

    /// Done all the same, though the agent has said no.
    @Test func aFailureLooksAnew() async {
        let linker = Linker(["usual"]), store = LinkStore(linker)
        await store.look()
        await linker.set(works: false)
        await linker.set(linked: ["usual"]) // done all the same
        store.turn(store.logins[0], on: true)
        #expect(await eventually { store.logins[0].isLinked && store.steps.isEmpty })
        #expect(store.linkedLately == ["usual"])
    }

    /// By hand, in a terminal: "Try again" beside a switch that stands as it was wanted would send them in circles.
    @Test func whatWasWantedAndIsSoIsNoFailureAnyMore() async {
        let linker = Linker(["usual"], old: ["usual"]), store = LinkStore(linker)
        await store.look()
        await linker.set(works: false)
        for (isOn, wrong, right) in [(true, ([], ["usual"]), ["usual"]), (false, ([], ["usual"]), []), (false, (["usual"], []), [])] as [(Bool, (Set<String>, Set<String>), Set<String>)] {
            await linker.set(linked: wrong.0, old: wrong.1)
            store.turn(store.logins[0], on: isOn)
            #expect(await eventually { store.steps == ["usual": .failed(on: isOn)] })
            await store.look()
            #expect(store.steps == ["usual": .failed(on: isOn)], "nothing has changed")
            await linker.set(linked: right)
            await store.look()
            #expect(store.steps.isEmpty && store.linkedLately == right)
        }
        await linker.set(linked: ["usual"])
        await store.look()
        store.turn(store.logins[0], on: true) // it was so before the click
        #expect(await eventually { await linker.clicks == 4 && store.steps.isEmpty })
    }

    /// What is to be done once after it is of no use later.
    @Test func onlyWhatWasLinkedSinceTheStartIsLate() async {
        let linker = Linker(["usual", "work"], linked: ["usual"]), store = LinkStore(linker)
        await store.look()
        #expect(store.linkedLately.isEmpty)
        store.turn(store.logins[1], on: true)
        #expect(await eventually { store.linkedLately == ["work"] })
        await store.look()
        #expect(store.linkedLately == ["work"])
        store.turn(store.logins[1], on: false)
        #expect(await eventually { store.linkedLately.isEmpty })
    }

    @Test func tellsWhyThereIsNoLogin() async {
        let linker = Linker([]), store = LinkStore(linker)
        #expect(store.absence == nil && LinkStore(nil).absence == .unsupported)
        await store.look()
        #expect(store.absence == .silent)
        await linker.set(ids: ["usual"])
        await store.look()
        #expect(store.absence == nil && store.logins.count == 1)
    }

    /// A "no" is meant for connecting. One that is connected has to be kept working, and has no cross: it would do nothing.
    @Test func aRefusalDoesNotHoldBackAnUpdate() async {
        let old = LinkStore(Linker(["usual", "work"], old: ["usual"])), new = LinkStore(Linker(["usual"]))
        await old.look()
        await new.look()
        #expect(offer(new)?.canRefuse == true && offer(old)?.canRefuse == false)
        wish.isRefused = true
        #expect(offer(new) == nil && offer(old)?.title == "Update Claude Connection")
        wish.isWanted = false
        #expect(offer(old) == nil, "where nothing would be shown it is of no use")
        wish.isWanted = true
        old.accept()
        #expect(offer(old)?.canRefuse == false && module(old).section?.tiles().count == 1)
        #expect(await eventually { offer(old)?.state == .done })
        wish.isWanted = false
        #expect(offer(old) == nil)
    }

    @Test func theModuleLooksAndHearsOfTheWish() async {
        let store = LinkStore(Linker(["usual"])), module = module(store)
        var signals: [HubSignal] = []
        let hub = ModuleHub([module])
        hub.start { signals.append($0) }
        #expect(await eventually { signals.last?.glance?.words == "Connect Claude" })
        wish.isWanted = false
        #expect(await eventually { signals.last?.glance == nil })
        #expect(await ModuleContract.endsWhenCancelled(module))
    }
}
