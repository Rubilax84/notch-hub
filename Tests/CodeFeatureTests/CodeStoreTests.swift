@testable import CodeFeature
@testable import CodeHosts
import Foundation
@testable import HubKit
import Testing
import TestSupport

@MainActor @Suite(.timeLimit(.minutes(1)))
struct CodeStoreTests {
    private let host = FakeHost(), lab = FakeHost("GitLab")

    /// For what must not happen.
    private func pause() async { try? await Task.sleep(for: .milliseconds(60)) }

    /// A desk that has asked once.
    private func start(_ hosts: FakeHost...) async -> CodeDesk {
        let desk = CodeDesk(host)
        if hosts.count == 2 { desk.setHosts(hosts[0], hosts[1]) }
        desk.run()
        #expect(await eventually { desk.waited.count == 1 && desk.news.isHeard })
        return desk
    }

    /// Lets time go by, and has all that are due asked.
    private func pass(_ seconds: TimeInterval, _ desk: CodeDesk) async {
        let before = desk.waited.count
        desk.pass(seconds)
        #expect(await eventually { desk.waited.count > before })
    }

    @Test func asksAtTheStartAndThenEveryFiveMinutes() async {
        host.say(mine: [CodeDesk.item(1)])
        let desk = await start()
        #expect(host.asked == 1 && desk.store.list.rest.count == 1 && desk.waited == [300])
        await pass(300, desk)
        #expect(host.asked == 2)
        await pass(299, desk)
        #expect(host.asked == 2 && desk.waited.last == 1, "one that ended early is only followed by the rest of it")
        await desk.stop()
    }

    @Test func everyMinuteWhileABuildRuns() async {
        host.say(mine: [CodeDesk.item(1, "x", .running)])
        let desk = await start()
        #expect(desk.waited == [60])
        host.say(asked: [CodeDesk.item(1, "x", .running, role: .reviewer)])
        await pass(60, desk)
        #expect(host.asked == 2 && desk.waited.last == 300)
        await desk.stop()
    }

    @Test func whileSomebodyLooksItIsKeptFresh() async {
        let desk = await start()
        desk.now += 30
        var views: [Task<Void, Never>] = []
        for opened in 1...2 { // on two displays, one after the other: each begins a wait anew
            views.append(Task { await desk.store.watch() })
            #expect(await eventually { desk.waited.count == 1 + opened && desk.waited.last == 30 })
        }
        await pause()
        #expect(host.asked == 1, "it is not a minute old")
        await pass(30, desk)
        #expect(host.asked == 2 && desk.waited.last == 60)
        views[0].cancel()
        await views[0].value
        await pause()
        #expect(desk.waited.last == 60, "the other is open still")
        views[1].cancel()
        await views[1].value
        #expect(await eventually { desk.waited.last == 300 })
        desk.now += 100
        let late = Task { await desk.store.watch() }
        #expect(await eventually { host.asked == 3 }, "older than a minute, it is asked at once")
        late.cancel()
        await late.value
        await desk.stop()
    }

    @Test func whileItIsHeldNobodyIsAskedAndThenAtOnce() async {
        let desk = await start()
        desk.news.say(.hold)
        await pause()
        let waits = desk.waited.count
        desk.pass(3600)
        let view = Task { await desk.store.watch() }
        await pause()
        #expect(host.asked == 1 && desk.waited.count == waits, "and nothing is waited for")
        view.cancel()
        await view.value
        desk.news.say(.askNow)
        #expect(await eventually { host.asked == 2 && desk.waited.last == 300 })
        desk.now += 10
        desk.news.say(.hold)
        desk.news.say(.askNow)
        #expect(await eventually { desk.waited.last == 50 }, "a minute after the last asking")
        #expect(host.asked == 2)
        await pass(50, desk)
        #expect(host.asked == 3)
        await desk.stop()
    }

    @Test func onlyOneAskingAtATime() async {
        let desk = await start()
        host.hold(true)
        desk.pass(300)
        #expect(await eventually { host.asked == 2 })
        for _ in 0..<3 { desk.news.say(.askNow) }
        await pause()
        #expect(host.asked == 2)
        host.hold(false)
        #expect(await eventually { host.ended == 2 && desk.waited.last == 60 })
        #expect(host.asked == 2)
        await desk.stop()
    }

    @Test func aRefusalHoldsOnlyTheOneThatRefuses() async {
        lab.say(.refused(until: CodeDesk.start + 1000))
        let desk = await start(host, lab)
        #expect(desk.waited == [300])
        await pass(300, desk)
        await pass(300, desk)
        await pass(300, desk)
        #expect(host.asked == 4 && lab.asked == 1 && desk.waited.last == 100)
        await pass(100, desk)
        #expect(host.asked == 4 && lab.asked == 2)
        await desk.stop()
    }

    @Test func aFailureIsAQuietLineAndTakesNothingAway() async {
        host.say(.silent)
        lab.say(mine: [CodeDesk.item(2, host: "GitLab")])
        let desk = await start(host, lab)
        #expect(desk.store.troubles.isEmpty, "one that never told anything may not be in use")
        host.say(mine: [CodeDesk.item(1)])
        await pass(300, desk)
        for (answer, trouble) in [(CodeAnswer.silent, CodeTrouble.silent), (.refused(until: nil), .refused)] {
            host.say(answer)
            await pass(300, desk)
            #expect(desk.store.troubles == [host.login: trouble] && desk.store.list.rest.count == 2)
        }
        host.say(.told(CodeReport(mine: [CodeDesk.item(1)], asked: [], builds: nil, refusal: CodeRefusal(until: nil))))
        await pass(900, desk)
        #expect(desk.store.troubles == [host.login: .refused] && desk.store.list.rest.count == 2 && host.asked == 5)
        await pass(300, desk)
        #expect(host.asked == 5, "though it has told something, it is left in peace")
        host.say(mine: nil)
        await pass(600, desk)
        #expect(desk.store.troubles == [host.login: .partial] && desk.store.list.rest.count == 2, "it was whole before")
        host.say(mine: [])
        await pass(300, desk)
        #expect(desk.store.troubles.isEmpty && desk.store.list.rest.count == 1)
        await desk.stop()
    }

    /// A login that ran out is not "all is well". What it had told may be over, so it goes.
    @Test func whoeverSignsOutSaysSoAndIsAskedAgainInAnHour() async {
        host.say(mine: [CodeDesk.item(1)])
        let desk = await start()
        host.say(.silent)
        await pass(300, desk)
        #expect(desk.store.troubles.count == 1)
        host.say(.signedOut)
        await pass(300, desk)
        #expect(desk.store.list.isEmpty && desk.store.troubles == [host.login: .signedOut] && desk.waited.last == 3600)
        #expect(desk.store.summary?.spoken(at: desk.now) == "Code, GitHub: signed out")
        host.say(mine: [CodeDesk.item(1)], asked: [CodeDesk.item(2, role: .reviewer)])
        await pass(3600, desk)
        #expect(desk.store.troubles.isEmpty && desk.store.list.rows.count == 2 && desk.store.tidings.reviews.isEmpty, "what was asked meanwhile is no news: it may have been there before")
        host.say(.signedOut)
        await pass(300, desk)
        desk.setHosts()
        await pass(3600, desk)
        #expect(desk.store.troubles.isEmpty, "a login that is not there any more complains of nothing")
        await desk.stop()
    }

    @Test func oneThatWasNeverSignedInSaysNothing() async {
        host.say(.signedOut)
        let desk = await start()
        #expect(desk.store.troubles.isEmpty && desk.store.summary == nil)
        await desk.stop()
    }

    /// There may be no tile to look at, so the opening itself has them asked.
    @Test func toOpenTheHubAsksAgainButNotTwiceInAMinute() async {
        host.say(.signedOut)
        let desk = await start()
        #expect(desk.waited == [3600] && host.asked == 1)
        desk.now += 59
        desk.module.opened()
        await pause()
        #expect(host.asked == 1 && desk.waited.last == 3541, "nor later by itself")
        desk.now += 1
        host.say(mine: [CodeDesk.item(1)])
        desk.module.opened()
        #expect(await eventually { host.asked == 2 && desk.store.list.rows.count == 1 && desk.waited.last == 300 })
        desk.now += 60
        desk.news.say(.hold)
        await pause()
        desk.module.opened()
        await pause()
        #expect(host.asked == 2, "nobody can be reached")
        await desk.stop()
    }

    /// Closed again, the hub asks as seldom as before.
    @Test func anOpeningCountsOnlyOnce() async {
        lab.say(.signedOut)
        let desk = await start(host, lab)
        desk.now += 59
        desk.module.opened()
        #expect(await eventually { desk.waited.last == 241 })
        await pass(241, desk)
        #expect(host.asked == 2 && lab.asked == 1)
        await desk.stop()
    }

    @Test func aLookThatIsRefusedIsRefusedToWhoeverOpensTheHub() async {
        host.say(.refused(until: CodeDesk.start + 1000))
        let desk = await start()
        desk.now += 100
        desk.module.opened()
        await pause()
        #expect(host.asked == 1)
        await desk.stop()
    }

    /// Where a company wants its own sign-in it is so at each asking: nobody can do anything about it from here.
    @Test func aPartThatWasNeverToldIsOnlyALineOnThePage() async {
        let part = CodeAnswer.told(CodeReport(mine: [], asked: [], builds: [], isPartial: true)), whole = CodeAnswer.told(CodeReport(mine: [], asked: [], builds: []))
        host.say(part)
        let desk = await start()
        await pass(300, desk)
        #expect(desk.store.troubles == [host.login: .neverWhole] && desk.store.summary == nil)
        #expect(CodeNotes(desk.store.troubles).lines == ["GitHub told only a part"])
        host.say(whole)
        await pass(300, desk)
        host.say(part)
        await pass(300, desk)
        #expect(desk.store.troubles == [host.login: .partial] && desk.store.summary?.spoken(at: desk.now) == "Code, GitHub told only a part")
        desk.setHosts()
        await pass(300, desk)
        desk.setHosts(host)
        await pass(3600, desk)
        #expect(desk.store.troubles == [host.login: .neverWhole], "one that comes again begins anew")
        await desk.stop()
    }

    /// The settings tell of it: without that a switch would be on, and nothing would ever come.
    @Test func saysThatNobodyIsSignedInOnceItKnows() async {
        let desk = CodeDesk()
        #expect(desk.module.lack() == nil, "nobody has looked yet")
        desk.run()
        #expect(await eventually { desk.waited.count == 1 && desk.module.lack() == "Needs a login." })
        for (first, second, isAlone) in [(.signedOut, .signedOut, true), (.told(CodeReport(mine: [], asked: [], builds: [])), .signedOut, false), (.silent, .signedOut, false), (.signedOut, .refused(until: nil), false)] as [(CodeAnswer, CodeAnswer, Bool)] {
            host.say(first)
            lab.say(second)
            desk.setHosts(host, lab)
            await pass(3600, desk)
            #expect((desk.module.lack() != nil) == isAlone, "\(first), \(second)")
        }
        await desk.stop()
    }

    @Test func hostsComeAndGo() async {
        host.say(mine: [CodeDesk.item(1, "x", .running)])
        let desk = CodeDesk()
        desk.run()
        #expect(await eventually { desk.waited == [3600] })
        desk.setHosts(host)
        await pass(3600, desk)
        #expect(host.asked == 1 && desk.store.list.front.count == 1 && !desk.store.hasSeveralHosts)
        lab.say(mine: [CodeDesk.item(1, host: "GitLab")])
        desk.setHosts(host, lab)
        await pass(60, desk)
        #expect(desk.store.hasSeveralHosts)
        desk.setHosts(lab)
        await pass(60, desk)
        #expect(desk.store.list.front.isEmpty && desk.store.list.rest.count == 1 && !desk.store.hasSeveralHosts)
        await desk.stop()
    }

    @Test func whatHappenedIsNewUntilTheHubWasOpen() async {
        host.say(mine: [CodeDesk.item(1, "x", .failed)])
        let desk = await start()
        host.say(mine: [CodeDesk.item(1, "x", .failed), CodeDesk.item(2, "x", .failed)], asked: [CodeDesk.item(3, role: .reviewer)])
        await pass(300, desk)
        #expect(desk.store.tidings.reviews.count == 1)
        let told = desk.told
        desk.store.markSeen()
        #expect(desk.store.tidings.reviews.isEmpty && desk.told == told + 1)
        await pass(300, desk)
        #expect(desk.store.tidings.reviews.isEmpty)
        await desk.stop()
    }

    @Test func aBuildThatNeverEndsIsNotAskedAboutForEver() async {
        host.say(mine: [CodeDesk.item(1, "x", .running, ago: 119)])
        let desk = await start()
        #expect(desk.waited == [60])
        await pass(60, desk)
        #expect(desk.waited.last == 300 && desk.store.list.rest.map(\.status.state) == [.open])
        await desk.stop()
    }

    /// What held it was heard by the one before; whoever begins hears of the display and the network anew.
    @Test func aNewBeginningIsNotHeldByWhatWasBefore() async {
        let desk = await start()
        desk.news.say(.hold)
        await pause()
        await desk.stop()
        desk.now += 600
        desk.run()
        #expect(await eventually { host.asked == 2 })
        await desk.stop()
    }

    @Test func itsEndEndsTheAskingAndItCanBeginAgain() async {
        let desk = await start()
        host.hold(true)
        host.say(mine: [CodeDesk.item(1)])
        desk.pass(300)
        #expect(await eventually { host.asked == 2 })
        await desk.stop()
        #expect(host.ended == 2 && desk.store.list.isEmpty, "what was broken off is not taken for an answer")
        host.hold(false)
        desk.news.say(.askNow)
        desk.pass(600)
        await pause()
        #expect(host.asked == 2, "nobody is there")
        desk.now -= 600
        desk.run()
        #expect(await eventually { host.asked == 3 && desk.store.list.rest.count == 1 && desk.isWaiting })
        await desk.stop()
        #expect(await eventually { !desk.isWaiting }, "and nothing waits any more")
    }
}
