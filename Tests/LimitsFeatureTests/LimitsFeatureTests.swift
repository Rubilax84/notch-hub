import AppKit
import Foundation
import HubKit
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
        desk.now += LimitsStore.fresh - 1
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
        #expect(await eventually { desk.waited.last == 3601 })
        #expect(Glance(desk.store.lines)?.text == "95")
        let told = desk.told
        desk.now += 2 * 3600
        desk.endWait()
        #expect(await eventually { desk.told > told })
        #expect(Glance(desk.store.lines) == nil && desk.store.lines.map(\.front.percent) == [10])
        #expect(await eventually { desk.waited.last == 3 * 3600 + 1 }, "then until the figure is too old: \(desk.waited)")
        let waits = desk.waited.count
        desk.now += 3 * 3600
        desk.endWait()
        #expect(await eventually { desk.store.lines.isEmpty })
        await pause()
        #expect(desk.waited.count == waits && desk.agents.asked == 1, "nothing more to wait for, and nobody was asked")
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
    static func isEmpty(_ desk: Desk) -> Bool { ModuleHub([desk.module]).signal.title != "Limits" }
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
            #expect((Glance(desk.store.lines) != nil) == (percent >= 90))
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

    @Test func theGlanceSpeaksForTheOneNearestToItsLimit() throws {
        func glance(_ percents: Double...) -> Glance? {
            var book = LimitBook()
            book.hear(percents.enumerated().map { Desk.reading("Agent \($0)", "secret", Desk.window($1)) }, at: Desk.start)
            return Glance(book.lines(at: Desk.start))
        }
        #expect(glance() == nil && glance(89) == nil)
        let warning = try #require(glance(20, 90))
        #expect(warning.urgency == .warning && warning.text == "90" && warning.color == .yellow)
        #expect(warning.label == "Agent 1 has used 90 percent of its limit", "whose login it is stays out of what is read aloud")
        #expect(glance(100)?.color == .red && glance(100)?.text == "100")
    }

    @Test func everySymbolExists() throws {
        let glance = try #require(Glance([Desk.line(Desk.reading("Claude", nil, Desk.window(95)))]))
        #expect(NSImage(systemSymbolName: glance.symbol, accessibilityDescription: nil) != nil)
        for percent in stride(from: 0.0, through: 100, by: 5) {
            #expect(NSImage(systemSymbolName: Desk.window(percent).symbol, accessibilityDescription: nil) != nil)
        }
        #expect(Set(stride(from: 0.0, through: 100, by: 5).map { Desk.window($0).symbol }).count == 4)
        #expect([0, 89, 90, 100].map { Desk.window($0).color } == [.secondary, .secondary, .yellow, .red])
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

    @Test func namesAWindowByItsLength() {
        let locale = Locale(identifier: "en_GB")
        #expect([300, 90, 1440, 10_080, 43_200].map { Desk.window(1, $0).name(.narrow, locale: locale) } == ["5h", "2h", "24h", "Week", "30d"])
        #expect(Desk.window(1, 300).name(.wide, locale: locale) == "5 hours")
    }

    @Test func saysAllOfItAloud() {
        let reading = Desk.reading("Claude", "work", Desk.window(12), Desk.window(34, 10_080, in: 30), Desk.window(56, 10_080, in: 30, models: "Fable"), ago: 20)
        #expect(words(reading).spoken == "Claude, work, 5 hours: 12 percent used, Week of Fable: 56 percent used, Resets Mon 23:15, 20 min ago")
        #expect(words(Desk.reading("Codex", nil, Desk.window(12, in: nil))).spoken == "Codex, 5 hours: 12 percent used")
    }
}
