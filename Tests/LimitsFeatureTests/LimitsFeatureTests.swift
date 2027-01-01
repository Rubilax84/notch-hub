import AppKit
import Foundation
@testable import HubKit
import HubStyle
@testable import Limits
@testable import LimitsFeature
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

@MainActor @Suite(.timeLimit(.minutes(1)))
struct LimitsStoreTests {
    private let desk = Desk()

    /// Runs, is looked at once, and has its answer.
    private func look() async {
        let before = desk.agents.asked
        desk.store.request()
        #expect(await eventually { desk.agents.asked == before + 1 && desk.store.phase == .answered })
    }

    private func start() async {
        desk.run()
        #expect(await eventually { desk.store.hasSource })
    }

    /// For what must not happen.
    private func pause() async { try? await Task.sleep(for: .milliseconds(60)) }

    @Test func asksNobodyUntilItIsLookedAt() async {
        await start()
        await pause()
        #expect(desk.agents.asked == 0 && desk.store.phase == .unasked && desk.told == 1)
        desk.agents.say([Desk.reading("Claude", nil, Desk.window(20))])
        await look()
        #expect(desk.store.lines.map(\.front.percent) == [20])
        await desk.stop()
    }

    @Test func askingAgainTakesFiveMinutes() async {
        await start()
        desk.agents.say([Desk.reading("Claude", nil, Desk.window(20))])
        await look()
        desk.now += LimitPace.fresh - 1
        desk.store.request()
        await pause()
        #expect(desk.agents.asked == 1)
        desk.now += 1
        await look()
        desk.now -= 3600 // the clock was set back
        await look()
        #expect(desk.agents.asked == 3)
        await desk.stop()
    }

    /// As before the network is there.
    @Test func whereNobodyCouldTellItIsAskedAgainSoon() async {
        await start()
        await look()
        desk.now += LimitPace.retry - 1
        desk.store.request()
        await pause()
        #expect(desk.agents.asked == 1, "but not at each opening")
        desk.now += 1
        desk.agents.say([], [Desk.reading("Claude", nil, Desk.window(20, in: nil))])
        await look()
        desk.now += LimitPace.retry
        desk.store.request()
        await pause()
        #expect(desk.agents.asked == 2, "one has told: the other may never do")
        desk.now += LimitPace.fresh
        desk.agents.say([])
        desk.agents.haveNone()
        await look()
        desk.now += LimitPace.retry
        desk.store.request()
        await pause()
        #expect(desk.agents.asked == 3, "to have none is an answer")
        await desk.stop()
    }

    @Test func whileItIsSeenItIsAskedEveryFiveMinutes() async {
        await start()
        let looking = Task { await desk.store.watch() }
        #expect(await eventually { desk.agents.asked == 1 && desk.store.phase == .answered && desk.waited == [301] })
        desk.now += 301
        desk.endWait()
        #expect(await eventually { desk.agents.asked == 2 && desk.waited.count == 2 })
        looking.cancel()
        await looking.value
        desk.now += 301
        desk.endWait()
        await pause()
        #expect(desk.agents.asked == 2, "nobody looks any more")
        await desk.stop()
    }

    @Test func theNextQuestionIsFiveMinutesAfterTheLast() {
        var pace = LimitPace()
        #expect(pace.rest(at: Desk.start) == 301)
        pace.begin(at: Desk.start)
        #expect(pace.rest(at: Desk.start + 120) == 181 && pace.rest(at: Desk.start + 900) == 1 && pace.rest(at: Desk.start - 900) == 301)
    }

    @Test func whereNobodyHasALimitThereIsNothingToSay() async {
        await start()
        #expect(!SectionFrame.isEmpty(desk), "nobody has answered yet")
        desk.agents.haveNone()
        await look()
        #expect(SectionFrame.isEmpty(desk) && ModuleContract.breaches(of: desk.module).isEmpty)
        desk.now += LimitPace.fresh
        desk.agents.say([])
        desk.module.opened() // there is no tile that could ask
        #expect(await eventually { desk.agents.asked == 2 && desk.store.phase == .answered })
        #expect(!SectionFrame.isEmpty(desk), "that it could not be found out is worth a word")
        await desk.stop()
    }

    @Test func aLimitNearItsEndIsToldUntilTheHubWasOpen() async {
        await start()
        desk.agents.say([Desk.reading("Claude", nil, Desk.window(95, in: 1))])
        await look()
        #expect(desk.module.glance()?.text == "95")
        let told = desk.told
        desk.module.section?.seen()
        #expect(desk.module.glance() == nil && desk.told == told + 1 && desk.store.lines.map(\.front.percent) == [95], "only the closed notch is done with it")
        desk.now += LimitPace.fresh
        desk.agents.say([Desk.reading("Claude", nil, Desk.window(99, in: 0.9), ago: -5)])
        await look()
        #expect(desk.module.glance() == nil, "the same one")
        await desk.stop()
    }

    @Test func twoOpeningsInARowMakeOneAsking() async {
        await start()
        desk.agents.hold(true)
        for _ in 0..<3 { desk.store.request() }
        #expect(await eventually { desk.agents.asked == 1 && desk.store.phase == .asking })
        for _ in 0..<3 { desk.store.request() }
        desk.agents.hold(false)
        #expect(await eventually { desk.store.phase == .answered })
        await pause()
        #expect(desk.agents.asked == 1)
        await desk.stop()
    }

    @Test func aWindowThatHasStartedAnewIsAskedForAtOnce() async {
        await start()
        desk.agents.say([Desk.reading("Claude", nil, Desk.window(95, in: 0.02), Desk.window(10, 10_080, in: 60))]) // in 72 s
        await look()
        desk.now += 73
        await look()
        desk.store.request()
        await pause()
        #expect(desk.agents.asked == 2, "but once: the agents may go on telling the old one")
        await desk.stop()
    }

    @Test func tellsWhenAUsedUpLimitEnds() async {
        await start()
        desk.agents.say([
            Desk.reading("Claude", nil, Desk.window(100, in: 2), Desk.window(100, 10_080, in: 40)), // held up by the later one
            Desk.reading("Claude", "work", Desk.window(100, in: 2), Desk.window(99, 10_080, in: 40)),
            Desk.reading("Claude", "one", Desk.window(20), Desk.window(100, 10_080, in: 40, models: "Fable")), // another model goes on
            Desk.reading("Claude", "mute", Desk.window(100, in: nil)),
        ])
        await look()
        func end(_ profile: String?) -> Date? { desk.store.end(ofUsedUp: LimitOwner(agent: "Claude", profile: profile)) }
        #expect(end(nil) == Desk.start + 40 * 3600 && end("work") == Desk.start + 2 * 3600)
        #expect(end("one") == nil && end("mute") == nil && end("nobody") == nil)
        #expect(desk.store.end(ofUsedUp: LimitOwner(agent: "Codex")) == nil)
        await desk.stop()
    }

    /// Whoever has two agents and sees the figure of one only takes it for that of the other.
    @Test func whoGaveNoFigureIsNamedBesideTheOthers() async {
        let claude = LimitOwner(agent: "Claude"), work = LimitOwner(agent: "Claude", profile: "work")
        func entries() -> [String] { desk.store.entries(at: desk.now).map(\.spoken) }
        await start()
        desk.agents.say([Desk.reading("Codex", nil, Desk.window(2, in: nil))])
        desk.agents.fail(work, claude)
        #expect(desk.store.mute.isEmpty)
        await look()
        #expect(entries() == ["Codex, 5 hours: 2 percent used", "Claude, No figures", "Claude, work, No figures"])
        #expect(desk.store.spoken.hasSuffix(". Claude, No figures. Claude, work, No figures"))

        desk.agents.say([Desk.reading("Codex", nil, Desk.window(2, in: nil))], [Desk.reading("Claude", nil, Desk.window(20, in: nil))])
        desk.agents.fail()
        desk.now += LimitPace.fresh
        await look()
        #expect(desk.store.mute.isEmpty, "the one tells now, the other is not asked any more")

        desk.agents.say([Desk.reading("Codex", nil, Desk.window(2, in: nil))])
        desk.agents.fail(claude)
        desk.now += LimitPace.fresh
        await look()
        #expect(desk.store.mute.isEmpty && desk.store.lines.count == 2, "its earlier figure still stands")
        await desk.stop()
    }

    @Test func whoHasNoLimitIsNotNamed() async {
        await start()
        desk.agents.say([Desk.reading("Codex", nil, Desk.window(2, in: nil))], [])
        await look()
        #expect(desk.store.mute == [LimitOwner(agent: "Agent 1")])
        desk.agents.haveNone()
        desk.now += LimitPace.fresh
        await look()
        #expect(desk.store.mute.isEmpty && desk.store.lines.count == 1)
        await desk.stop()
    }

    @Test func whereNobodyGaveAFigureOneLineSaysSo() async {
        await start()
        desk.agents.say([])
        await look()
        #expect(desk.store.lines.isEmpty && desk.store.silence == "The agents gave no figures" && desk.store.isShown)
        await desk.stop()
    }

    @Test func whatWasShownStaysWhileItAsksAndEachAnswerIsShownAsItComes() async {
        await start()
        desk.agents.say([Desk.reading("Claude", nil, Desk.window(20))])
        await look()
        desk.now += 600
        desk.agents.hold(true)
        desk.agents.say([])
        desk.store.request()
        #expect(await eventually { desk.store.phase == .asking })
        #expect(desk.store.lines.map(\.owner.agent) == ["Claude"])
        desk.agents.hold(false)
        #expect(await eventually { desk.store.phase == .answered })

        desk.now += 600
        desk.agents.say([Desk.reading("Codex", nil, Desk.window(30), ago: -20)], [Desk.reading("Antigravity", nil, Desk.window(5))])
        desk.agents.hold(true, from: 1)
        desk.store.request()
        #expect(await eventually { desk.store.lines.map(\.owner.agent) == ["Codex", "Claude"] })
        #expect(desk.store.phase == .asking, "the slower one is still asked")
        desk.agents.hold(false)
        #expect(await eventually { desk.store.phase == .answered })
        #expect(desk.store.lines.map(\.owner.agent) == ["Codex", "Claude", "Antigravity"], "one that says nothing keeps its last figure")
        await desk.stop()
    }

    /// The Mac may have slept through it: then the wait ends late, and the figure is gone all the same.
    @Test func theGlanceEndsWithItsWindow() async {
        await start()
        desk.agents.say([Desk.reading("Claude", nil, Desk.window(95, in: 1), Desk.window(10, 10_080, in: 60))])
        await look()
        #expect(await eventually { desk.waiting == [3601] })
        #expect(desk.module.glance()?.text == "95")
        let told = desk.told
        desk.now += 2 * 3600
        desk.endWait()
        #expect(await eventually { desk.told > told })
        #expect(desk.module.glance() == nil && desk.store.lines.map(\.front.percent) == [10])
        #expect(await eventually { desk.waiting == [3 * 3600 + 1] }, "then until the figure is too old: \(desk.waited)")
        desk.now += 3 * 3600
        desk.endWait()
        #expect(await eventually { desk.store.lines.isEmpty })
        await pause()
        #expect(desk.waiting.isEmpty && desk.agents.asked == 1, "nothing more to wait for, and nobody was asked")
        await desk.stop()
    }

    @Test func withoutAnAgentThereIsNothing() async {
        desk.agents.leave()
        desk.run()
        #expect(await eventually { desk.told == 1 })
        #expect(!desk.store.hasSource && desk.store.lines.isEmpty)
        desk.store.request()
        #expect(await eventually { desk.store.phase == .answered })
        #expect(!desk.store.hasSource && desk.agents.asked == 0)
        await desk.stop()
    }

    @Test func anAgentThatLeavesKeepsItsFigureUntilItIsOld() async {
        await start()
        desk.agents.say([Desk.reading("Claude", nil, Desk.window(20, 10_080, in: 60))])
        await look()
        desk.agents.leave()
        desk.now += 600
        desk.store.request()
        #expect(await eventually { !desk.store.hasSource && desk.store.phase == .answered })
        #expect(desk.store.lines.count == 1 && !SectionFrame.isEmpty(desk))
        await desk.stop()
    }

    @Test func itsEndEndsTheAskingAndItCanBeginAgain() async {
        await start()
        desk.agents.hold(true)
        desk.store.request()
        #expect(await eventually { desk.agents.asked == 1 })
        await desk.stop()
        desk.store.request() // nobody is there to hear it
        desk.agents.hold(false)
        desk.agents.say([Desk.reading("Claude", nil, Desk.window(95))])
        await start()
        await pause()
        #expect(desk.agents.asked == 1)
        await look()
        #expect(desk.store.lines.count == 1, "what was broken off does not count as asked")
        #expect(await eventually { !desk.waited.isEmpty })
        await desk.stop()
        let told = desk.told
        desk.now += 3 * 3600
        desk.endWait()
        await pause()
        #expect(desk.told == told, "and nothing waits any more")
    }
}

/// Whether the hub would leave the section out, asked of a real hub.
@MainActor
enum SectionFrame {
    static func isEmpty(_ desk: Desk) -> Bool { ModuleHub([desk.module]).tiles.isEmpty }
}

@MainActor @Suite(.timeLimit(.minutes(1)))
struct LimitsModuleTests {
    private let desk = Desk()

    private func show(_ readings: LimitReading...) async {
        desk.agents.say(readings)
        desk.run()
        #expect(await eventually { desk.store.hasSource })
        desk.store.request()
        #expect(await eventually { desk.store.phase == .answered })
    }

    @Test func keepsItsWordInEachOfItsStates() async {
        #expect(ModuleContract.breaches(of: desk.module).isEmpty && SectionFrame.isEmpty(desk), "before it runs")
        for percent in [0.0, 50, 89, 90, 99, 100] {
            let desk = Desk()
            desk.run()
            #expect(await eventually { desk.store.hasSource })
            #expect(ModuleContract.breaches(of: desk.module).isEmpty && !SectionFrame.isEmpty(desk), "before it is asked")
            desk.agents.hold(true)
            desk.agents.say([Desk.reading("Claude", "work", Desk.window(percent))])
            desk.store.request()
            #expect(await eventually { desk.store.phase == .asking })
            #expect(ModuleContract.breaches(of: desk.module).isEmpty, "while it asks")
            desk.agents.hold(false)
            #expect(await eventually { desk.store.phase == .answered })
            #expect(ModuleContract.breaches(of: desk.module).isEmpty && !SectionFrame.isEmpty(desk), "\(percent)")
            #expect((desk.module.glance() != nil) == (percent >= 90))
            await desk.stop()
        }
        await show()
        #expect(ModuleContract.breaches(of: desk.module).isEmpty && !SectionFrame.isEmpty(desk), "nobody told anything")
        await desk.stop()
        let nobody = Desk()
        nobody.agents.leave()
        nobody.run()
        #expect(await eventually { nobody.told == 1 })
        #expect(ModuleContract.breaches(of: nobody.module).isEmpty && SectionFrame.isEmpty(nobody))
        await nobody.stop()
    }

    @Test func endsWhenItIsTurnedOff() async {
        #expect(await ModuleContract.endsWhenCancelled(desk.module))
        let asking = Desk()
        asking.agents.hold(true)
        asking.run()
        #expect(await eventually { asking.store.hasSource })
        asking.store.request()
        #expect(await eventually { asking.agents.asked == 1 })
        let began = ContinuousClock.now
        await asking.stop()
        #expect(began.duration(to: .now) < .seconds(2))
    }

    @Test func toOpenTheHubIsToAskAndToCloseItBreaksNothingOff() async throws {
        let shell = desk.shell()
        defer { shell.surfaces.values.forEach { $0.remove() } }
        desk.agents.hold(true)
        desk.agents.say([Desk.reading("Claude", nil, Desk.window(95))])
        #expect(await eventually { desk.store.hasSource })
        try await Task.sleep(for: .milliseconds(100))
        #expect(desk.agents.asked == 0, "while it is closed")
        shell.surfaces.values.forEach { $0.handle(.clicked) } // on both displays
        #expect(await eventually { desk.agents.asked == 1 })
        shell.surfaces.values.forEach { $0.handle(.dismissed) }
        try await Task.sleep(for: .milliseconds(900)) // until its view is gone
        #expect(desk.store.phase == .asking)
        desk.agents.hold(false)
        #expect(await eventually { shell.surfaces[9]?.model.signal.glance?.text == "95" })
        #expect(desk.agents.asked == 1)
    }

    @Test func theTileLeadsToEveryWindow() async throws {
        let shell = desk.shell()
        defer { shell.surfaces.values.forEach { $0.remove() } }
        desk.agents.say([Desk.reading("Claude", nil, Desk.window(37), Desk.window(59, 10_080, in: 40), Desk.window(11, 10_080, in: 40, models: "Fable"))])
        #expect(await eventually { desk.store.hasSource })
        let surface = try #require(shell.surfaces[9]), panel = try #require(surface.panel)
        surface.handle(.clicked)
        func tile() -> NSObject? { AccessibleTree(panel).elements.first { ($0.value(forKey: "accessibilityLabel") as? String)?.hasPrefix("Limits. Claude, 5 hours: 37") == true } }
        #expect(await eventually { tile() != nil })
        #expect(!AccessibleTree(panel).words.contains { $0.contains("Fable") }, "the rings have the fullest")
        tile()?.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
        #expect(await eventually { AccessibleTree(panel).words.contains { $0.hasPrefix("Claude, 5 hours: 37") && $0.contains("Week of Fable: 11") } })
        #expect(desk.agents.asked == 1, "the page asks no second time")
    }

    @Test func theGlanceSpeaksForTheOneNearestToItsLimit() throws {
        func glance(_ percents: Double...) -> Glance? {
            var warnings = LimitWarnings()
            warnings.settle(percents.enumerated().map { Desk.warning(Desk.reading("Agent \($0)", "secret", Desk.window($1))) })
            return warnings.front.map(Glance.init)
        }
        #expect(glance() == nil && glance(89) == nil)
        let warning = try #require(glance(20, 90))
        #expect(warning.urgency == .warning && warning.text == "90" && warning.color == Palette.yellow)
        #expect(warning.label == "Agent 1 has used 90 percent of its limit", "whose login it is stays out of what is read aloud")
        #expect(warning.words == "Agent 1 secret 90%" && Glance(Desk.warning(Desk.reading("Claude", nil, Desk.window(95)))).words == "Claude 95%")
        #expect(glance(100)?.color == Palette.rose && glance(100)?.text == "100")
        #expect(warning.note == .init(id: "Agent 1 secret 9", title: "Agent 1 secret", state: "90% used", color: Palette.yellow))
    }

    /// With the figure and the logins of the moment in which it is said, and without the hub being told of anything for that.
    @Test func whatIsSaidOfALimitIsAsItIsThen() async {
        let desk = Desk()
        desk.agents.say([Desk.reading("Claude", "work", Desk.window(90))])
        desk.run()
        #expect(await eventually { desk.store.phase == .unasked && desk.store.hasSource })
        desk.store.request()
        #expect(await eventually { desk.module.happenings().count == 1 })
        let happening = desk.module.happenings()[0]
        #expect(happening.spoken?.phrase()?.named.hasPrefix("Claude has used 90 percent of its 5-hour limit.") == true)
        desk.agents.say([Desk.reading("Claude", "work", Desk.window(94))], [Desk.reading("Claude", nil, Desk.window(10))])
        desk.now += 600
        desk.store.request()
        #expect(await eventually { desk.store.lines.count == 2 })
        #expect(happening.spoken?.phrase()?.named.hasPrefix("Claude's work login has used 94 percent of its 5-hour limit.") == true && desk.module.happenings() == [happening])
        await desk.stop()
    }

    @Test func eachLimitLightsTheNotchUpNearItsEndAndWhenItIsUsedUp() {
        var warnings = LimitWarnings()
        func happen(_ percents: Double...) -> [Happening] {
            warnings.settle(percents.enumerated().map { Desk.warning(Desk.reading("Agent \($0)", nil, Desk.window($1))) })
            return warnings.unseen.map { Happening($0) }
        }
        let near = happen(20, 90, 95)
        #expect(near.map(\.weight) == [.warning, .warning] && near.map(\.color) == [Palette.yellow, Palette.yellow] && happen(20, 91, 99) == near, "a few percent more are the same")
        let full = happen(20, 91, 100)
        #expect(full[0] == near[0] && full[1].what != near[1].what && full[1].weight == .failure && full[1].color == Palette.red)
        warnings.markSeen()
        #expect(happen(20, 91, 100).isEmpty)
    }

    @Test func everySymbolExists() {
        let glance = Glance(Desk.warning(Desk.reading("Claude", nil, Desk.window(95))))
        #expect(NSImage(systemSymbolName: glance.symbol, accessibilityDescription: nil) != nil)
        #expect([0, 89, 90, 99, 100].map { Desk.window($0).color } == [.white, .white, Palette.yellow, Palette.yellow, Palette.rose])
        #expect([0, 89, 90, 99, 100].map { Desk.window($0).warning } == [nil, nil, [Palette.yellow], [Palette.yellow], [Palette.red]])
    }
}

@MainActor
struct LimitWordsTests {
    private func words(_ reading: LimitReading, after minutes: Double = 0) -> LimitWords {
        LimitWords(line: Desk.line(reading), now: Desk.start + minutes * 60, locale: Locale(identifier: "en_GB"), timeZone: .gmt)
    }

    @Test(arguments: [(2.0, "Resets 19:15"), (23.9, "Resets 17:09"), (24, "Resets Mon 17:15"), (143.9, "Resets Sat 17:09"), (144, "Resets 2 Jan")])
    func tellsWhenItStartsAnew(hours: Double, expected: String) {
        #expect(words(Desk.reading("Claude", nil, Desk.window(1, 10_080, in: hours))).reset == expected)
    }

    @Test func aResetThatIsNotKnownIsNotTold() {
        #expect(words(Desk.reading("Claude", nil, Desk.window(1, in: nil))).reset == nil)
    }

    @Test func tellsTheAgeOnceItMatters() {
        let reading = Desk.reading("Claude", nil, Desk.window(1))
        #expect(words(reading).age == nil && words(reading, after: 5).age == nil)
        #expect(words(reading, after: 20).age == "20 min ago")
        #expect(words(Desk.reading("Claude", nil, Desk.window(1), ago: nil)).age == "age unknown")
    }

    @Test func saysOnceWhatTheFiguresAreOf() {
        let reading = Desk.reading("Claude", nil, Desk.window(1)), fresh = words(reading), old = words(reading, after: 20)
        #expect(fresh.heading(isFirst: true) == "used" && fresh.heading(isFirst: false) == nil)
        #expect(old.heading(isFirst: true) == "20 min ago · used" && old.heading(isFirst: false) == "20 min ago")
    }

    @Test func namesAWindowByItsLength() {
        let locale = Locale(identifier: "en_GB")
        #expect([300, 90, 1440, 10_080, 43_200].map { Desk.window(1, $0).name(locale: locale) } == ["5 hours", "2 hours", "24 hours", "Week", "30 days"])
        #expect(Desk.window(1, 10_080, models: "Fable").name(locale: locale) == "Week of Fable")
    }

    @Test func saysAllOfItAloud() {
        let reading = Desk.reading("Claude", "work", Desk.window(12), Desk.window(34, 10_080, in: 30), Desk.window(56, 10_080, in: 30, models: "Fable"), ago: 20)
        #expect(words(reading).spoken == "Claude, work, 5 hours: 12 percent used, Week of Fable: 56 percent used, Resets Mon 23:15, 20 min ago")
        #expect(words(Desk.reading("Codex", nil, Desk.window(12, in: nil))).spoken == "Codex, 5 hours: 12 percent used")
        #expect(words(reading).spoken(reading.windows)
            == "Claude, work, 5 hours: 12 percent used, Resets 19:15, Week: 34 percent used, Resets Mon 23:15, Week of Fable: 56 percent used, Resets Mon 23:15, 20 min ago")
    }

    @Test func theTileNotesTheOldestFigureOrThatThereAreMore() {
        let fresh = Desk.reading("Claude", nil, Desk.window(1)), old = Desk.reading("Codex", nil, Desk.window(1), ago: 20)
        let older = Desk.reading("Gemini", nil, Desk.window(1), ago: 90), undated = Desk.reading("Other", nil, Desk.window(1), ago: nil)
        #expect(LimitsTile.note([], of: 0, shown: 0) == nil && LimitsTile.note([words(fresh)], of: 1, shown: 1) == nil)
        #expect(LimitsTile.note([words(fresh)], of: 3, shown: 1) == "2 more")
        #expect(LimitsTile.note([words(fresh)], of: 2, shown: 2) == nil, "the other one is there, without a figure")
        #expect(LimitsTile.note([words(fresh)], of: 5, shown: 4) == "1 more", "those without figures are shown too")
        #expect(LimitsTile.note([words(fresh), words(old), words(older), words(undated)], of: 6, shown: 4) == words(older).age)
        #expect(LimitsTile.note([words(fresh), words(undated)], of: 2, shown: 2) == "age unknown")
    }

    /// Of a tile of half the hub, without its margins. One that was wider pushed the tile beyond the others.
    @Test(arguments: [["work", "Claude", "Codex", "Antigravity"], ["Antigravity", "Claude", "Codex", "work"], ["a", "b", "c"]], [false, true])
    func fourAgentsFitIntoHalfATile(names: [String], isMute: Bool) throws {
        let room = (SurfaceLayout.openWidth - 2 * 12 - TileSurface.spacing) / 2 - 2 * 12
        let grid = AgentGrid(shown: names.map { name in
            let reading = Desk.reading("Claude", name, Desk.window(100, in: 2), Desk.window(100, 10_080, in: 40))
            return LimitEntry(owner: reading.owner, words: isMute ? nil : words(reading))
        })
        #expect(try #require(ImageRenderer(content: grid).nsImage).size.width <= room, "with every name in its full size")
    }

    @Test(arguments: [
        (70, 70, 191, 89.5, 89.5), (74, 97, 191, 82, 97), (97, 74, 191, 97, 82),   // in the middle, or as far from it as a long one needs
        (74, 74, 400, 194, 194), (120, 60, 191, 119, 60),                          // a wide tile; one that fits only just not
        (120, 130, 191, 89.5, 89.5), (60, 300, 191, 60, 119), (300, 60, 191, 119, 60), (10, 10, 0, 0, 0),
    ] as [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)])
    func theSecondColumnBeginsWhereThereIsRoomForIt(first: CGFloat, second: CGFloat, width: CGFloat, one: CGFloat, two: CGFloat) {
        #expect(TwoColumns.widths(first, second, gap: 12, in: width) == (one, two))
    }

    @Test func aLoginIsCalledByItsOwnName() {
        #expect(LimitOwner(agent: "Claude").shortName == "Claude" && LimitOwner(agent: "Claude", profile: "work").shortName == "work")
    }
}

@MainActor
struct LimitLookTests {
    @Test func everyAgentHasItsColoursAndAStrangerToo() {
        let owners = [LimitOwner(agent: "Claude"), LimitOwner(agent: "Codex"), LimitOwner(agent: "Antigravity"), LimitOwner(agent: "Claude", profile: "work")]
        let colors = owners.map(AgentColors.colors)
        #expect(colors[0] == [Palette.coral, Palette.orange] && Set(colors).count == 4)
        let stranger = AgentColors.colors(of: LimitOwner(agent: "Nobody knows it"))
        #expect(stranger.count == 2 && stranger == AgentColors.colors(of: LimitOwner(agent: "Nobody knows it")))
    }

    @Test func wordsCanBeReadOnItsTiles() {
        let desk = Desk()
        for tint in [ModuleTile.limits(desk.store).tint, LimitsPage.tint] {
            for color in [Palette.lilac, Palette.yellow, Palette.rose, .white] { #expect(Contrast.least(color, on: tint) >= Contrast.enough) }
            #expect(Contrast.leastQuiet(on: tint) >= Contrast.enough)
        }
    }
}

struct LimitWarningsTests {
    private func warning(_ percent: Double, _ minutes: Int = 300, of agent: String = "Claude", _ profile: String? = nil, models: String? = nil) -> LimitWarning {
        LimitWarning(owner: LimitOwner(agent: agent, profile: profile), window: LimitWindow(minutes: minutes, models: models, percent: percent, resets: nil)!)
    }

    @Test func eachIsToldUntilItWasSeen() {
        var warnings = LimitWarnings()
        warnings.settle([warning(89), warning(91, 10_080), warning(95, of: "Codex")])
        #expect(warnings.front == warning(95, of: "Codex"))
        warnings.markSeen()
        #expect(warnings.front == nil)
        warnings.settle([warning(92), warning(94, 10_080), warning(100, of: "Codex")])
        #expect(warnings.front == warning(92), "that one alone has got there since")
        for other in [warning(90, 10_080, "work"), warning(90, 10_080, models: "Fable")] {
            warnings.markSeen()
            warnings.settle([warning(92), warning(94, 10_080), other])
            #expect(warnings.front == other)
        }
    }

    @Test func oneThatHasBegunAnewIsToldAgain() {
        var warnings = LimitWarnings()
        for between in [[], [warning(3)]] {
            warnings.settle([warning(95)])
            warnings.markSeen()
            warnings.settle(between)
            #expect(warnings.front == nil)
            warnings.settle([warning(90)])
            #expect(warnings.front == warning(90))
        }
    }
}

@MainActor
struct LimitLedgerTests {
    private let owner = LimitOwner(agent: "Claude"), week = Desk.window(40, 10_080, in: 60), fable = Desk.window(11, 10_080, in: 60, models: "Fable")

    @Test func keepsEveryWindowOfTheReadingThatIsShown() {
        var ledger = LimitLedger()
        #expect(ledger.windows(of: owner, at: Desk.start).isEmpty)
        ledger.hear([Desk.reading("Claude", nil, fable, week, Desk.window(20))], at: Desk.start)
        #expect(ledger.windows(of: owner, at: Desk.start) == [Desk.window(20), week, fable], "the short one first, then that for all models")
        #expect(ledger.windows(of: owner, at: Desk.start + 3 * 3600) == [week, fable], "the short one has started anew")
        #expect(ledger.windows(of: LimitOwner(agent: "Codex"), at: Desk.start).isEmpty)
    }

    @Test func anOlderReadingDoesNotChangeThem() {
        var ledger = LimitLedger()
        ledger.hear([Desk.reading("Claude", nil, week, fable)], at: Desk.start)
        ledger.hear([Desk.reading("Claude", nil, week, ago: 20)], at: Desk.start)
        #expect(ledger.windows(of: owner, at: Desk.start) == [week, fable])
        ledger.hear([Desk.reading("Claude", nil, Desk.window(41, 10_080, in: 60), ago: -1)], at: Desk.start + 60)
        #expect(ledger.windows(of: owner, at: Desk.start + 60).map(\.percent) == [41])
    }

    @Test func aReadingFromTheFutureIsOneOfNow() {
        var ledger = LimitLedger()
        ledger.hear([Desk.reading("Claude", nil, week, ago: -30)], at: Desk.start)
        #expect(ledger.windows(of: owner, at: Desk.start) == [week])
    }
}
