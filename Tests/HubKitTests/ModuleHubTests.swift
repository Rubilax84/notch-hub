@testable import HubKit
import Foundation
import NotchShell
import SwiftUI
import Testing
import TestSupport

/// A module of the tests' own making, whose parts are set by hand.
@MainActor
private final class Fake {
    let changes = ModuleChanges()
    var glance: Glance?, attention: Attention?
    var isEmpty = true
    private(set) var seen = 0, runs = 0

    func module(_ id: String) -> HubModule {
        HubModule(
            id: .init(id), name: id.capitalized, changes: changes, run: { self.runs += 1 }, glance: { self.glance },
            section: ModuleSection(isEmpty: { self.isEmpty }, seen: { self.seen += 1 }) { _ in Text(id) },
            attention: ModuleAttention(current: { self.attention }) { _ in Text(id) }
        )
    }

    func set(_ change: (Fake) -> Void) {
        change(self)
        changes.tell()
    }
}

private func glance(_ urgency: Glance.Urgency, _ symbol: String) -> Glance {
    Glance(urgency: urgency, symbol: symbol, color: .blue, label: symbol)
}

private func attention(_ title: String) -> Attention { Attention(id: UUID(), title: title, announcement: title) }

struct ArbiterTests {
    @Test func theMostUrgentGlanceIsShownAndTheFirstAmongEquals() {
        let voices = [nil, glance(.ongoing, "music"), glance(.news, "done"), glance(.ongoing, "build")].map { Voice(glance: $0) }
        #expect(Arbiter.glance(voices)?.symbol == "music")
        #expect(Arbiter.glance(voices + [Voice(glance: glance(.warning, "hot"))])?.symbol == "hot")
        #expect(Arbiter.glance([Voice(glance: glance(.waiting, "ask")), Voice(glance: glance(.warning, "hot"))])?.symbol == "ask")
        #expect(Arbiter.glance([Voice()]) == nil && Arbiter.glance([]) == nil)
    }

    @Test func theUrgenciesAreInOrder() {
        #expect(Glance.Urgency.allCases.sorted() == [.news, .ongoing, .warning, .waiting])
    }

    @Test func whatIsShownStaysUntilItIsOver() {
        let silent = Voice(), asking = Voice(attention: attention("a"))
        #expect(Arbiter.attending([silent, asking, asking], current: nil) == 1)
        #expect(Arbiter.attending([asking, silent, asking], current: 2) == 2, "an earlier module does not push it away")
        #expect(Arbiter.attending([asking, silent, silent], current: 2) == 0)
        #expect(Arbiter.attending([silent, silent], current: 1) == nil)
    }
}

@MainActor
struct ModuleHubTests {
    private let first = Fake(), second = Fake()
    private var hub: ModuleHub { ModuleHub([first.module("agents"), second.module("music")]) }

    @Test func withoutModulesItIsAQuietHub() {
        let hub = ModuleHub([])
        #expect(hub.signal == HubSignal(title: "Notch Hub") && hub.sections.isEmpty && hub.attending == nil)
    }

    @Test func aModuleWithNothingButARunIsNotSeen() {
        let changes = ModuleChanges(), hub = ModuleHub([HubModule(id: .init("bare"), name: "Bare", changes: changes, run: {})])
        changes.tell()
        hub.seen()
        #expect(hub.signal == HubSignal(title: "Notch Hub") && hub.sections.isEmpty)
    }

    @Test func onlyFilledSectionsAreShownInTheOrderOfTheModules() {
        let hub = hub
        second.set { $0.isEmpty = false }
        #expect(hub.sections.map(\.name) == ["Music"] && hub.signal.title == "Music")
        first.set { $0.isEmpty = false }
        #expect(hub.sections.map(\.name) == ["Agents", "Music"] && hub.signal.title == "Notch Hub")
        second.set { $0.isEmpty = true }
        #expect(hub.sections.map(\.name) == ["Agents"] && hub.signal.title == "Agents")
    }

    @Test func theShellHearsOfEachChangeOnce() async throws {
        let hub = hub
        var heard: [HubSignal] = []
        hub.start { heard.append($0) }
        first.set { $0.glance = glance(.ongoing, "a") }
        first.changes.tell()
        second.set { $0.glance = glance(.news, "b") } // less urgent: nothing to see
        second.set { $0.glance = glance(.warning, "b") }
        #expect(heard.map(\.glance?.symbol) == [nil, "a", "b"])
        for _ in 0..<100 where first.runs + second.runs < 2 { try await Task.sleep(for: .milliseconds(5)) }
        #expect(first.runs == 1 && second.runs == 1)
    }

    @Test func theAttentionOfOneModuleIsFinishedBeforeAnothers() {
        let hub = hub, a = attention("a"), b = attention("b")
        second.set { $0.attention = b }
        first.set { $0.attention = a }
        #expect(hub.signal.attention == b && hub.attending?.name == "Music")
        second.set { $0.attention = nil }
        #expect(hub.signal.attention == a && hub.attending?.name == "Agents")
        first.set { $0.attention = nil }
        #expect(hub.signal.attention == nil)
        #expect(hub.attending?.name == "Agents", "its page is still seen while the hub closes")
    }

    @Test func onlyWhatWasShownHasBeenSeen() {
        let hub = hub
        first.set { $0.isEmpty = false }
        hub.seen()
        #expect(first.seen == 1 && second.seen == 0)
    }
}

@MainActor
struct ModuleContractTests {
    private func module(glance: Glance? = nil, attention: Attention? = nil, name: String = "M", run: @escaping () async -> Void = {}) -> HubModule {
        HubModule(id: .init("m"), name: name, changes: ModuleChanges(), run: run, glance: { glance },
                  attention: ModuleAttention(current: { attention }) { _ in Text("") })
    }

    @Test func aModuleThatKeepsItsWordHasNoBreaches() {
        #expect(ModuleContract.breaches(of: module()).isEmpty)
        #expect(ModuleContract.breaches(of: module(glance: glance(.news, "envelope"), attention: attention("Look"))).isEmpty)
    }

    @Test func everyBreachIsNamed() {
        let mute = Glance(urgency: .news, symbol: "", color: .blue, text: "1234", label: "")
        #expect(ModuleContract.breaches(of: module(glance: mute, attention: attention(""), name: "")).count == 6)
        var asked = 0
        let restless = HubModule(id: .init("r"), name: "R", changes: ModuleChanges(), run: {}, glance: { asked += 1; return glance(.news, "\(asked)") })
        #expect(ModuleContract.breaches(of: restless).count == 1)
    }

    @Test func aRunHasToEnd() async {
        #expect(await ModuleContract.endsWhenCancelled(module(run: { try? await Task.sleep(for: .seconds(60)) })))
        let stubborn = module(run: { await withCheckedContinuation { go in Task.detached { try? await Task.sleep(for: .milliseconds(600)); go.resume() } } })
        #expect(await !ModuleContract.endsWhenCancelled(stubborn, within: .milliseconds(100)))
    }
}
