@testable import HubKit
import Foundation
import HubStyle
@testable import NotchShell
import SpokenWords
import SwiftUI
import Testing
import TestSupport

/// A module of the tests' own making, whose parts are set by hand.
@MainActor
private final class Fake {
    let changes = ModuleChanges()
    var glance: Glance?, attention: Attention?
    var tiles: [ModuleTile] = []
    var isEmpty: Bool {
        get { tiles.isEmpty }
        set { tiles = newValue ? [] : [.plain("tile")] }
    }
    var hasClosed = false
    var happenings: [Happening] = [], opensNotes = false, hasPage = true, glow: Color?
    private(set) var asked: [String] = []
    private(set) var shown = 0, seen = 0, runs = 0, opened = 0

    func module(_ id: String) -> HubModule {
        let closed = ClosedTiles(areThere: { self.hasClosed }, show: { self.shown += 1 })
        return HubModule(
            id: .init(id), name: id.capitalized, changes: changes, run: { self.runs += 1 }, glance: { self.glance },
            happenings: { self.happenings }, glow: { self.glow }, openNote: { self.asked.append($0); return self.opensNotes },
            section: hasPage ? ModuleSection(tiles: { self.tiles }, seen: { self.seen += 1 }, closed: closed) { _ in Text("Page of \(id)") } : ModuleSection(tiles: { self.tiles }, closed: closed),
            attention: ModuleAttention(current: { self.attention }) { _ in Text(id) }, opened: { self.opened += 1 }
        )
    }

    func set(_ change: (Fake) -> Void) {
        change(self)
        changes.tell()
    }
}

private extension ModuleTile {
    static func plain(_ id: String, _ width: Width = .full, opensPage: Bool = true, label: String = "words") -> ModuleTile {
        ModuleTile(id: id, width: width, tint: Tint(.blue, .purple), opensPage: opensPage, label: { label }) { _ in Text(id) }
    }
}

private func glance(_ urgency: Glance.Urgency, _ symbol: String) -> Glance {
    Glance(urgency: urgency, symbol: symbol, color: .blue, words: symbol, label: symbol)
}

private func attention(_ title: String) -> Attention { Attention(id: UUID(), title: title, announcement: title) }

struct TileGridTests {
    @Test(arguments: [
        ([], []), ([.full], [0..<1]), ([.half], [0..<1]), ([.half, .half], [0..<2]), ([.half, .full, .half], [0..<1, 1..<2, 2..<3]),
        ([.full, .half, .half, .half, .full], [0..<1, 1..<3, 3..<4, 4..<5]), ([.half, .half, .half, .half], [0..<2, 2..<4]),
    ] as [([ModuleTile.Width], [Range<Int>])])
    func twoHalvesInARowShareIt(widths: [ModuleTile.Width], rows: [Range<Int>]) {
        #expect(TileGrid.rows(of: widths) == rows)
    }
}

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

    @Test func whatIsClosedIsHadBackFromEveryModule() {
        let one = Fake(), two = Fake(), hub = ModuleHub([one.module("one"), two.module("two"), HubModule(id: .init("plain"), name: "Plain", changes: ModuleChanges(), run: {})])
        let command = MenuCommand.showClosed(of: hub)
        #expect(!hub.hasClosed && !command.isThere() && command.staysOpen && command.title == "Show Closed Items")
        two.set { $0.hasClosed = true }
        #expect(hub.hasClosed && command.isThere(), "though nothing of it has a tile")
        command.action()
        #expect(one.shown == 1 && two.shown == 1)
        two.set { $0.hasClosed = false }
        #expect(!command.isThere())
    }

    @Test func withoutModulesItIsAQuietHub() {
        let hub = ModuleHub([])
        #expect(hub.signal == HubSignal(title: "Notch Hub") && hub.tiles.isEmpty && hub.attending == nil)
    }

    @Test func aModuleWithNothingButARunIsNotSeen() {
        let changes = ModuleChanges(), hub = ModuleHub([HubModule(id: .init("bare"), name: "Bare", changes: changes, run: {})])
        changes.tell()
        hub.seen()
        #expect(hub.signal == HubSignal(title: "Notch Hub") && hub.tiles.isEmpty)
    }

    @Test func theTilesOfAllStandInTheOrderOfTheModules() {
        let hub = hub
        second.set { $0.tiles = [.plain("a"), .plain("b")] }
        #expect(hub.tiles.map(\.module.name) == ["Music", "Music"])
        first.set { $0.tiles = [.plain("a")] }
        #expect(hub.tiles.map { "\($0.module.name) \($0.tile.id)" } == ["Agents a", "Music a", "Music b"])
        #expect(Set(hub.tiles.map(\.id)).count == 3, "two modules may call their tiles alike")
        func order(_ urgency: Glance.Urgency?) -> [String] {
            second.set {
                $0.tiles = [ModuleTile(id: "half", width: .half, tint: Tint(.blue, .blue, strength: 0)) { _ in Text("") }, .plain("full")]
                $0.glance = urgency.map { glance($0, "bell") }
            }
            return hub.tiles.map { "\($0.module.name) \($0.tile.id)" }
        }
        let usual = ["Music half", "Agents a", "Music full"]
        #expect(order(.warning) == ["Music full", "Music half", "Agents a"], "what is wrong comes first, then the figures")
        #expect(hub.tiles.map(\.alarm) == [.warning, nil, nil])
        #expect(order(.waiting) == order(.warning))
        first.set { $0.glance = glance(.waiting, "hand") }
        #expect(order(.warning) == ["Agents a", "Music full", "Music half"], "who waits stands before what is wrong")
        first.set { $0.tiles.append(ModuleTile(id: "list", width: .full, tint: Tint(.blue, .blue), isCalledFor: false, opensPage: false, label: { "" }) { _ in Text("") }) }
        #expect(order(.warning) == ["Agents a", "Music full", "Music half", "Agents list"], "what only stands beside an alert is none")
        first.set { $0.tiles.removeLast() }
        first.set { $0.glance = nil }
        for urgency in [nil, .news, .ongoing] as [Glance.Urgency?] { #expect(order(urgency) == usual) }
        second.set { $0.isEmpty = true }
        #expect(hub.tiles.map(\.module.name) == ["Agents"] && hub.signal.title == "Notch Hub")
    }

    @Test func aPageIsOpenOnOneDisplayAndForOneVisit() {
        let hub = hub, here = HubVisit(on: 1), there = HubVisit(on: 2)
        first.set { $0.isEmpty = false }
        second.set { $0.isEmpty = false }
        #expect(hub.page(in: here) == nil)
        hub.open(hub.tiles[1].module, in: here)
        #expect(hub.page(in: here)?.name == "Music" && hub.page(in: there) == nil)
        hub.open(hub.tiles[0].module, in: there)
        #expect(hub.page(in: here)?.name == "Music" && hub.page(in: there)?.name == "Agents")
        #expect(hub.page(in: here.next) == nil, "whoever opens the hub again begins with the overview")
        hub.goBack(in: there)
        #expect(hub.page(in: here)?.name == "Music" && hub.page(in: there) == nil)
    }

    @Test func aModuleThatVanishesTakesItsPageAlong() {
        let hub = hub, visit = HubVisit(on: 1)
        first.set { $0.isEmpty = false }
        second.set { $0.isEmpty = false }
        hub.open(hub.tiles[1].module, in: visit)
        first.set { $0.isEmpty = true }
        #expect(hub.page(in: visit)?.name == "Music", "another one leaves it alone")
        second.set { $0.isEmpty = true }
        #expect(hub.page(in: visit) == nil)
        second.set { $0.isEmpty = false }
        #expect(hub.page(in: visit) == nil, "and it does not come back by itself")
    }

    @Test func aTileLeadsOnlyWhereThereIsAPage() {
        let module = { (section: ModuleSection) in HubModule(id: .init("m"), name: "M", changes: ModuleChanges(), run: {}, section: section) }
        let bare = ModuleHub([module(ModuleSection(tiles: { [.plain("a")] }))])
        #expect(bare.tiles.map(\.opensPage) == [false])
        let full = ModuleHub([module(ModuleSection(tiles: { [.plain("a"), .plain("b", opensPage: false)] }) { _ in Text("") })])
        #expect(full.tiles.map(\.opensPage) == [true, false])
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
        hub.opened()
        #expect(first.opened == 1 && second.opened == 1, "also the one with nothing in it: it may have something once it has looked")
    }
}

@MainActor
struct SpokenOfModulesTests {
    /// Two modules may mean something else by the same name, and a card and a happening of one module the same.
    @Test func whomItIsAboutIsNamedWithTheModule() {
        func module(_ id: String) -> HubModule {
            HubModule(
                id: .init(id), name: id, changes: ModuleChanges(), run: {}, happenings: { [Happening("a", .news, .green, spoken: Spoken(.done, of: "s") { nil }), Happening("b", .news, .green, spoken: Spoken(.done) { nil }), Happening("c", .news, .green)] },
                attention: ModuleAttention(current: { Attention(id: UUID(), title: id, announcement: id, spoken: Spoken(.needed, of: "s") { nil }) }) { _ in Text("") }
            )
        }
        let signal = ModuleHub([module("m"), module("n")]).signal
        #expect(signal.happenings.map { $0.spoken?.subject } == ["m s", nil, nil, "n s", nil, nil] && signal.happenings.map { $0.spoken == nil } == [false, false, true, false, false, true])
        #expect(signal.attention?.spoken?.subject == "m s")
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
        #expect(ModuleContract.breaches(of: module(glance: mute, attention: attention(""), name: "")).count == 7)
        var asked = 0
        let restless = HubModule(id: .init("r"), name: "R", changes: ModuleChanges(), run: {}, glance: { asked += 1; return glance(.news, "\(asked)") })
        #expect(ModuleContract.breaches(of: restless).count == 1)
    }

    @Test func whatTheWordsOweTheHub() {
        func breaches(_ title: String, _ state: String) -> Int {
            var glance = glance(.news, "a")
            glance.note = .init(id: "n", title: title, state: state, color: .red)
            return ModuleContract.breaches(of: module(glance: glance)).count
        }
        #expect(breaches("Checkout", "Done") == 0 && breaches("", "Done") == 1 && breaches("Checkout", "") == 1 && breaches("Checkout", "Waits for you") == 1)
        func happen(_ all: @escaping () -> [Happening], glance: Glance?) -> Int {
            ModuleContract.breaches(of: HubModule(id: .init("m"), name: "M", changes: ModuleChanges(), run: {}, glance: { glance }, happenings: all)).count
        }
        let one = Happening("a", .news, .green)
        var asked = 0
        #expect(happen({ [one] }, glance: glance(.news, "a")) == 0 && happen({ [one, one] }, glance: glance(.news, "a")) == 1 && happen({ [one] }, glance: nil) == 1)
        #expect(happen({ asked += 1; return [Happening("\(asked)", .news, .green)] }, glance: glance(.news, "a")) == 1)
    }

    /// It is said to a room, and nobody can look at it twice.
    @Test func whatIsSaidAloudIsAShortSentence() {
        func breaches(_ named: String?, _ bare: String = "Done.") -> Int {
            let spoken = Spoken(.done) { named.map { SpokenPhrase(named: $0, bare: bare) } }
            let module = HubModule(
                id: .init("m"), name: "M", changes: ModuleChanges(), run: {}, glance: { glance(.news, "a") }, happenings: { [Happening("a", .news, .green, spoken: spoken)] },
                attention: ModuleAttention(current: { Attention(id: UUID(uuidString: "00000000-0000-0000-0000-000000000000")!, title: "T", announcement: "A", spoken: spoken) }) { _ in Text("") }
            )
            return ModuleContract.breaches(of: module).count / 2 // once for each of the two
        }
        #expect(breaches("Claude is done, in 3mf shop.") == 0 && breaches(nil) == 1)
        #expect(breaches("Done", "Done.") == 1 && breaches("Done.", "") == 1 && breaches(String(repeating: "a", count: 170) + ".") == 1)
        for sign in ["\"", "$", "é", "—", ":", "/"] { #expect(breaches("Done \(sign).") == 1, "\(sign)") }
    }

    @Test func whatATileOwesTheHub() {
        func breaches(_ tiles: [ModuleTile], hasPage: Bool = true) -> [String] {
            let section = hasPage ? ModuleSection(tiles: { tiles }) { _ in Text("") } : ModuleSection(tiles: { tiles })
            return ModuleContract.breaches(of: HubModule(id: .init("m"), name: "M", changes: ModuleChanges(), run: {}, section: section))
        }
        #expect(breaches([]).isEmpty && breaches([.plain("a"), .plain("b", opensPage: false, label: "")]).isEmpty)
        #expect(breaches([.plain("a"), .plain("a")]) == ["two of its tiles have one id: [\"a\", \"a\"]"])
        #expect(breaches([.plain("a")], hasPage: false) == ["“a” leads to a page that is not there"])
        #expect(breaches([.plain("a", label: "")]) == ["“a” is a button without words for VoiceOver"])
        #expect(breaches([.plain("a", opensPage: false)]) == ["nothing leads to its page"])
        #expect(breaches([.plain("a", opensPage: false)], hasPage: false).isEmpty)
        var asked = 0
        let restless = ModuleSection(tiles: { asked += 1; return [.plain("\(asked)", opensPage: false)] })
        #expect(ModuleContract.breaches(of: HubModule(id: .init("m"), name: "M", changes: ModuleChanges(), run: {}, section: restless)).count == 1)
    }

    @Test func aRunHasToEnd() async {
        #expect(await ModuleContract.endsWhenCancelled(module(run: { try? await Task.sleep(for: .seconds(60)) })))
        let stubborn = module(run: { await withCheckedContinuation { go in Task.detached { try? await Task.sleep(for: .milliseconds(600)); go.resume() } } })
        #expect(await !ModuleContract.endsWhenCancelled(stubborn, within: .milliseconds(100)))
    }
}

/// A click on the words of the closed notch, and what lights it up.
@MainActor
struct HubWordsTests {
    private let first = Fake(), second = Fake(), visit = HubVisit(on: 1)

    private func hub() -> ModuleHub { ModuleHub([first.module("first"), second.module("second")]) }
    private func says(_ fake: Fake, _ note: String? = nil, progress: String? = nil) {
        fake.isEmpty = false
        fake.glance = glance(.news, "a")
        fake.glance?.note = note.map { .init(id: $0, title: "Checkout", state: "Done", color: .green) }
        fake.glance?.progress = progress.map { .init(0.4, .blue, id: $0, title: "Export") }
    }

    @Test(arguments: [true, false]) func aClickGoesToTheModuleWhoseWordsTheyAre(opens: Bool) {
        says(first, "one")
        says(second, "two", progress: "work")
        second.opensNotes = opens
        let hub = hub()
        for (count, note) in ["two", "work"].enumerated() {
            #expect(hub.followNote(note, in: visit) == opens && first.asked.isEmpty && second.asked.count == count + 1)
            #expect(hub.page(in: visit)?.name == (opens ? nil : "Second"), "else its page is what the hub opens with")
            hub.goBack(in: visit)
        }
    }

    @Test func whatIsOverOrHasNoPageLeadsToTheOverview() {
        says(first, "one")
        first.hasPage = false
        let hub = hub()
        #expect(!hub.followNote("gone", in: visit) && first.asked.isEmpty && !hub.followNote("one", in: visit) && first.asked == ["one"])
        #expect(hub.page(in: visit) == nil)
    }

    @Test func theShellHearsWhatHasHappenedInEveryModule() {
        let hub = hub()
        var heard: [[Happening]] = []
        hub.start { heard.append($0.happenings) }
        first.set { $0.happenings = [Happening("a", .news, .green)] }
        second.set { $0.happenings = [Happening("a", time: .began(1), .waiting, .orange)] }
        #expect(heard == [[], [Happening("first a", .news, .green)], [Happening("first a", .news, .green), Happening("second a", time: .began(1), .waiting, .orange)]], "two may call something the same")
    }

    @Test func theShellHearsOfTheFirstGlow() {
        let hub = hub()
        var heard: [Color?] = []
        hub.start { heard.append($0.glow) }
        second.set { $0.glow = .yellow }
        first.set { $0.glow = .red }
        first.set { $0.glow = nil }
        second.set { $0.glow = nil }
        #expect(heard == [nil, .yellow, .red, .yellow, nil])
    }
}

/// Modules that come and go while the hub runs.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct ChangingModulesTests {
    /// Runs until it is cancelled, and then until it is let go.
    @MainActor
    private final class Part {
        let name: String
        let changes = ModuleChanges()
        var attention: Attention?, glance: Glance?
        private(set) var log: Log
        private var waiter: CheckedContinuation<Void, Never>?
        var holdsOn = false
        init(_ name: String, _ log: Log) { (self.name, self.log) = (name, log) }

        func module(_ id: String) -> HubModule {
            HubModule(
                id: .init(id), name: name, changes: changes, run: { await self.run() }, glance: { self.glance },
                section: ModuleSection(tiles: { [.plain("tile")] }) { _ in Text(self.name) },
                attention: ModuleAttention(current: { self.attention }) { _ in Text(self.name) }
            )
        }

        private func run() async {
            log.lines.append("\(name) runs")
            while !Task.isCancelled { try? await Task.sleep(for: .seconds(30)) }
            if holdsOn { await withCheckedContinuation { waiter = $0 } }
            log.lines.append("\(name) ended")
        }

        func letGo() { waiter?.resume(); waiter = nil }
        var isHolding: Bool { waiter != nil }
    }
    @MainActor private final class Log { var lines: [String] = [] }

    private let log = Log()
    private let visit = HubVisit(on: 1)

    @Test func theOthersGoOnUndisturbedAndTheNewOneWaitsForTheOldOne() async {
        let a = Part("a", log), old = Part("old", log), new = Part("new", log)
        old.holdsOn = true
        let hub = ModuleHub([a.module("a")]), kept = a.module("a")
        hub.start { _ in }
        #expect(await eventually { log.lines == ["a runs"] })
        hub.set([kept, old.module("b")])
        #expect(await eventually { log.lines == ["a runs", "old runs"] })
        hub.set([kept])
        #expect(await eventually { old.isHolding })
        hub.set([kept, new.module("b")])
        try? await Task.sleep(for: .milliseconds(50))
        #expect(log.lines == ["a runs", "old runs"]) // the old one still holds what both want
        old.letGo()
        #expect(await eventually { log.lines == ["a runs", "old runs", "old ended", "new runs"] })
        hub.set([])
        #expect(await eventually { log.lines.suffix(2).sorted() == ["a ended", "new ended"] })
    }

    @Test func oneThatWasTakenOutBeforeItsTurnNeverRuns() async {
        let old = Part("old", log), never = Part("never", log)
        old.holdsOn = true
        let hub = ModuleHub([old.module("b")])
        hub.start { _ in }
        #expect(await eventually { log.lines == ["old runs"] })
        hub.set([])
        #expect(await eventually { old.isHolding })
        hub.set([never.module("b")])
        hub.set([])
        old.letGo()
        #expect(await eventually { log.lines == ["old runs", "old ended"] })
        try? await Task.sleep(for: .milliseconds(50))
        #expect(log.lines.count == 2)
    }

    @Test func nothingRunsBeforeTheHubDoes() async {
        let late = Part("late", log), hub = ModuleHub([])
        hub.set([late.module("a")])
        try? await Task.sleep(for: .milliseconds(30))
        #expect(log.lines.isEmpty)
        hub.start { _ in }
        #expect(await eventually { log.lines == ["late runs"] })
        hub.set([])
    }

    @Test func whatWasTakenOutIsNotSeenNorHeard() {
        let part = Part("a", log), module = part.module("a")
        part.glance = glance(.waiting, "ask")
        part.attention = attention("old")
        let hub = ModuleHub([module])
        hub.open(module, in: visit)
        #expect(hub.page(in: visit)?.name == "a" && hub.signal.attention?.title == "old")
        hub.set([])
        #expect(hub.tiles.isEmpty && hub.page(in: visit) == nil && hub.signal.attention == nil && hub.signal.glance == nil)
        var signals = 0
        hub.start { _ in signals += 1 }
        part.attention = attention("late")
        part.changes.tell()
        #expect(signals == 1 && hub.signal.attention == nil)
        hub.open(module, in: visit) // a click on the tile that is just fading away
        hub.set([Part("new", log).module("a")])
        #expect(!hub.tiles.isEmpty && hub.page(in: visit) == nil) // and does not open the page of the one that comes after it
    }

    /// The card of the new one must not be announced while that of the old one is drawn.
    @Test func theNewOneOfAnIdTakesThePlaceOfTheOldOne() {
        let old = Part("old", log), new = Part("new", log)
        (old.attention, new.attention) = (attention("first"), attention("second"))
        let hub = ModuleHub([old.module("a")])
        #expect(hub.attending?.name == "old")
        hub.set([new.module("a")])
        #expect(hub.attending?.name == "new" && hub.signal.attention?.title == "second")
        #expect(hub.tiles.map(\.module.name) == ["new"])
    }
}
