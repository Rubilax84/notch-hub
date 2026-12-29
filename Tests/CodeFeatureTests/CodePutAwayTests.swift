@testable import CodeFeature
@testable import CodeHosts
import Foundation
@testable import HubKit
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

/// What the user has seen of the requests and builds, and is done with.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct CodePutAwayTests {
    private let host = FakeHost()

    private func start(_ away: PutAway = PutAway(), _ hosts: FakeHost...) async -> CodeDesk {
        let desk = CodeDesk(putAway: away, hosts.isEmpty ? [host] : hosts)
        desk.run()
        #expect(await eventually { desk.waited.count == 1 && desk.news.isHeard })
        return desk
    }

    private func pass(_ desk: CodeDesk, _ seconds: TimeInterval = 300) async {
        let before = desk.waited.count
        desk.pass(seconds)
        #expect(await eventually { desk.waited.count > before })
    }

    private func tile(_ desk: CodeDesk) -> ModuleTile? { desk.module.section?.tiles().first }
    /// What the tile shows, by the number of the request.
    private func front(_ desk: CodeDesk) -> String? { if case .row(let row)? = desk.store.summary?.front { row.id.name } else { nil } }

    /// Asked for changes, `began` minutes ago, on a request that was touched `ago` minutes ago.
    private func asked(_ number: Int, began: Double?, ago: Double = 5) -> CodeItem { CodeDesk.item(number, "x", .passed, .changesRequested, ago: ago, since: began) }

    @Test func thePutAwayIsGoneFromTheFrontAndTheNextStepsForward() async throws {
        host.say(mine: [CodeDesk.item(1, "x", .failed), asked(2, began: 30)], asked: [CodeDesk.item(3, role: .reviewer)])
        let desk = await start()
        #expect(front(desk) == "#1" && desk.module.glance()?.text == "2")
        for (next, glance) in [("#2", "1"), ("#3", nil)] as [(String, String?)] {
            tile(desk)?.putAway?()
            #expect(front(desk) == next && desk.module.glance()?.text == glance)
        }
        #expect(desk.store.list.groups.map(\.kind) == [.asked, .rest] && desk.store.list.groups.last?.rows.map(\.id.name) == ["#1", "#2"], "on the page they stand among the rest")
        #expect(desk.store.list.groups.last?.rows.map(\.status.state) == [.failed, .changesRequested], "as what they are")
        tile(desk)?.putAway?()
        #expect(tile(desk) == nil && ModuleContract.breaches(of: desk.module).isEmpty, "nothing is left that wants anything")
        await desk.stop()
    }

    /// Whatever the tile says, the user decides when it goes, and it is back once it is otherwise.
    @Test func everyTileCanBePutAwayAndComesBackWithAnotherState() async {
        let running = CodeDesk.item(1, "x", .running), passed = CodeDesk.branch(.passed, commit: "b1")
        let stories: [(CodeItem, same: CodeItem, other: CodeItem)] = [
            (CodeDesk.item(1, "x", .passed, .ready), CodeDesk.item(1, "x", .passed, .ready, commit: "c2", ago: -4), running),
            (CodeDesk.item(1, "x", .passed, .inReview), CodeDesk.item(1, "x", nil, .inReview, ago: -4), CodeDesk.item(1, "x", .passed, .ready)),
            (CodeDesk.item(1), CodeDesk.item(1, ago: -4), CodeDesk.item(1, isDraft: true)), (CodeDesk.item(1, isDraft: true), CodeDesk.item(1, isDraft: true, ago: -4), CodeDesk.item(1)),
            (running, CodeDesk.item(1, "x", .running, ago: -4), CodeDesk.item(1, "x", .running, commit: "c2", ago: -4)),
            (CodeDesk.item(1, "x", .stopped), CodeDesk.item(1, "x", .stopped, ago: -4), CodeDesk.item(1, "x", .stopped, commit: "c2")),
            (CodeDesk.item(1, "x", .manual), CodeDesk.item(1, "x", .manual, ago: -4), CodeDesk.item(1, "x", .manual, commit: "c2")),
            (CodeDesk.item(1, "x", .failed, ago: 15 * 24 * 60), CodeDesk.item(1, "x", .failed, ago: 1), CodeDesk.item(1, "x", .failed, commit: "c2")),
            (passed, CodeDesk.branch(.passed, commit: "b1", ago: 1), CodeDesk.branch(.passed, commit: "b2")),
            (CodeDesk.branch(.unknown), CodeDesk.branch(.unknown, ago: 1), CodeDesk.branch(.unknown, commit: "b2")),
        ]
        for (item, same, other) in stories {
            host.say(mine: [item])
            let desk = await start()
            #expect(tile(desk)?.putAway != nil && !desk.store.hasPutAway, "\(item)")
            tile(desk)?.putAway?()
            #expect(tile(desk) == nil && desk.store.hasPutAway && ModuleContract.breaches(of: desk.module).isEmpty, "\(item)")
            host.say(mine: [same])
            await pass(desk)
            #expect(tile(desk) == nil && desk.store.hasPutAway, "\(same)")
            host.say(mine: [other])
            await pass(desk)
            #expect(tile(desk) != nil && !desk.store.hasPutAway, "\(other)")
            await desk.stop()
        }
    }

    private func states(_ desk: CodeDesk) -> [CodeState] { desk.store.list.rows.map(\.front.state) }

    /// Beside a build that goes on failing.
    @Test func whatGoesWrongBesideWhatWasPutAwayIsTold() async throws {
        host.say(mine: [CodeDesk.item(1, "x", .failed)])
        let desk = await start()
        tile(desk)?.putAway?()
        #expect(tile(desk) == nil && desk.module.glance() == nil)
        host.say(mine: [CodeDesk.item(1, "x", .failed, .changesRequested, since: -5)])
        await pass(desk)
        #expect(states(desk) == [.changesRequested] && desk.module.glance()?.text == "1" && desk.store.summary?.kind == .broken)
        #expect(tile(desk)?.label().hasPrefix("Changes requested, x, ") == true)
        #expect(desk.store.list.groups.map(\.kind) == [.broken] && desk.store.list.rows.map(\.status.state) == [.failed], "the page says how it stands")
        #expect(desk.store.list.rows.map { $0.spoken(withHost: false, at: desk.now) }.allSatisfy { $0.hasPrefix("x, Build failed, ") })
        tile(desk)?.putAway?()
        #expect(tile(desk) == nil)
        host.say(mine: [CodeDesk.item(1, "x", .failed, .conflict, since: -5, asksForChanges: true)])
        await pass(desk)
        #expect(states(desk) == [.conflict] && desk.module.glance()?.text == "1")
        tile(desk)?.putAway?()
        #expect(tile(desk) == nil && desk.module.glance() == nil)
        host.say(mine: [CodeDesk.item(1, "x", .failed, .conflict, since: -9, asksForChanges: true)]) // one more review
        await pass(desk)
        #expect(states(desk) == [.changesRequested])
        await desk.stop()
    }

    @Test func whatIsWrongIsPutAwayOneByOne() async {
        host.say(mine: [CodeDesk.item(1, "x", .failed, .conflict, since: 30, asksForChanges: true)])
        let desk = await start()
        for state in [CodeState.failed, .conflict, .changesRequested] {
            #expect(states(desk) == [state] && desk.module.glance()?.text == "1")
            tile(desk)?.putAway?()
        }
        #expect(tile(desk) == nil && desk.store.hasPutAway)
        await desk.stop()
    }

    @Test func aBuildThatFailsAndIsMendedBringsNoOldReviewBack() async {
        host.say(mine: [asked(1, began: 30)])
        let desk = await start()
        tile(desk)?.putAway?()
        host.say(mine: [CodeDesk.item(1, "x", .failed, .changesRequested, commit: "c2", since: 30)])
        await pass(desk)
        #expect(states(desk) == [.failed] && desk.module.glance()?.text == "1")
        host.say(mine: [CodeDesk.item(1, "x", .passed, .changesRequested, commit: "c3", since: 30)])
        await pass(desk)
        #expect(tile(desk) == nil && desk.module.glance() == nil)
        await desk.stop()
    }

    /// As 0.6.0 has written them.
    @Test func theMarksOfAnEarlierVersionAreRead() async {
        let old = [("#1", "failed c1", nil), ("#2", "changes requested", CodeDesk.start - 1800), ("#3", "conflict", nil), ("#4", "review asked", nil)] as [(String, String, Date?)]
        let away = PutAway(old.map { PutAway.Mark(id: "GitHub acme/rocket \($0)", what: $1, since: $2, on: CodeDesk.start) })
        host.say(mine: [CodeDesk.item(1, "x", .failed), asked(2, began: 30), CodeDesk.item(3, "x", .passed, .conflict)], asked: [CodeDesk.item(4, role: .reviewer)])
        let desk = await start(away)
        #expect(tile(desk) == nil && desk.store.list.rows.count == 4 && away.marks.count == 4)
        await desk.stop()
    }

    @Test func allOfItCanBeHadBack() async {
        host.say(mine: [CodeDesk.item(1, "x", .failed), CodeDesk.item(2, "x", .passed, .ready)])
        let away = PutAway(), desk = await start(away)
        #expect(desk.module.section?.closed?.areThere() == false)
        tile(desk)?.putAway?()
        #expect(front(desk) == "#2" && desk.module.section?.closed?.areThere() == true)
        tile(desk)?.putAway?()
        #expect(tile(desk) == nil && desk.module.section?.closed?.areThere() == true)
        desk.module.section?.closed?.show()
        #expect(front(desk) == "#1" && desk.module.glance()?.text == "1" && desk.module.section?.closed?.areThere() == false && away.marks.isEmpty)
        tile(desk)?.putAway?()
        host.say(mine: [])
        await pass(desk)
        #expect(desk.module.section?.closed?.areThere() == false, "what is gone cannot be shown")
        await desk.stop()
    }

    @Test func aTroubleCanBePutAwayUntilItIsAnother() async {
        host.say(mine: [])
        let away = PutAway(), desk = await start(away)
        host.say(.silent)
        await pass(desk)
        #expect(tile(desk) != nil)
        tile(desk)?.putAway?()
        await pass(desk)
        #expect(tile(desk) == nil && desk.store.hasPutAway && away.marks.map(\.what) == ["silent"])
        host.say(.signedOut)
        await pass(desk)
        #expect(tile(desk)?.label() == "Code, GitHub: signed out" && away.marks.isEmpty)
        tile(desk)?.putAway?()
        #expect(tile(desk) == nil)
        desk.store.takeBack()
        #expect(tile(desk) != nil && !desk.store.hasPutAway)
        await desk.stop()
    }

    @Test func anotherStateBringsItBackAndTimeAloneDoesNot() async throws {
        host.say(mine: [asked(1, began: 30)])
        let desk = await start()
        tile(desk)?.putAway?()
        host.say(mine: [asked(1, began: 30, ago: -4)]) // somebody has written a word
        await pass(desk)
        #expect(tile(desk) == nil && desk.module.glance() == nil)
        host.say(mine: [asked(1, began: -4, ago: -4)]) // another review
        await pass(desk)
        #expect(front(desk) == "#1" && desk.module.glance()?.text == "1")
        tile(desk)?.putAway?()
        host.say(mine: [CodeDesk.item(1, "x", .passed, .conflict)])
        await pass(desk)
        #expect(front(desk) == "#1" && desk.store.summary?.kind == .broken)
        await desk.stop()
    }

    @Test func aBuildThatFailsAnewIsNew() async throws {
        host.say(mine: [CodeDesk.item(1, "x", .failed)])
        let desk = await start()
        tile(desk)?.putAway?()
        host.say(mine: [CodeDesk.item(1, "x", .failed, ago: -4)]) // one more of its checks has ended
        await pass(desk)
        #expect(tile(desk) == nil)
        host.say(mine: [CodeDesk.item(1, "x", .failed, commit: "c2")])
        await pass(desk)
        #expect(front(desk) == "#1")
        tile(desk)?.putAway?()
        for (state, wait) in [(CodeBuild.State.running, 300.0), (.failed, 60)] { // started again, on the same commit
            host.say(mine: [CodeDesk.item(1, "x", state, commit: "c2", from: desk.now)])
            await pass(desk, wait)
        }
        #expect(front(desk) == "#1" && desk.store.summary?.kind == .broken)
        await desk.stop()
    }

    /// GitHub says so for a while after each push to the branch it is to go into.
    @Test func whileItsHostDoesNotKnowNothingIsForgottenAndNothingComesBack() async throws {
        let conflict = CodeDesk.item(1, "x", .passed, .conflict), ready = CodeDesk.item(1, "x", .passed, .ready), review = CodeDesk.item(1, "x", .passed, .inReview)
        let unknown = CodeDesk.item(1, "x", .passed, .unknown), unsure = CodeDesk.item(1, "x", .passed, .inReview, knowsConflict: false)
        for (item, meanwhile) in [(conflict, unknown), (conflict, unsure), (ready, unknown), (review, unknown), (asked(1, began: 30), unknown)] {
            host.say(mine: [item])
            let desk = await start()
            tile(desk)?.putAway?()
            for next in [meanwhile, item] {
                host.say(mine: [next])
                await pass(desk)
                #expect(tile(desk) == nil && desk.store.hasPutAway, "\(next)")
            }
            host.say(mine: [CodeDesk.item(1, "x", .failed, meanwhile.request!.standing, knowsConflict: false)])
            await pass(desk)
            #expect(states(desk) == [.failed] && tile(desk) != nil, "what is certain is told")
            for next in [CodeDesk.item(1, "x", .passed, isDraft: true), item] {
                host.say(mine: [next])
                await pass(desk)
            }
            #expect(tile(desk) != nil, "it was otherwise, and is so again")
            await desk.stop()
        }
    }

    /// After a push: whether it can be merged is not known, but that it is being built is.
    @Test func aBuildThatRunsIsToldThoughItsHostDoesNotKnowTheRest() async {
        host.say(mine: [CodeDesk.item(1, "x", .passed, .ready)])
        let desk = await start()
        tile(desk)?.putAway?()
        host.say(mine: [CodeDesk.item(1, "x", .running, .unknown, commit: "c2", ago: -4)])
        await pass(desk)
        #expect(states(desk) == [.running] && tile(desk) != nil)
        await desk.stop()
    }

    @Test func itIsRememberedOverANewStart() async throws {
        var kept: [PutAway.Mark] = []
        let lab = FakeHost("GitLab")
        host.say(mine: [asked(1, began: 30)])
        lab.say(mine: [CodeDesk.item(7, "x", .failed, host: "GitLab")])
        let desk = await start(PutAway { kept = $0 }, host, lab)
        while let away = tile(desk)?.putAway { away() }
        await desk.stop()
        #expect(kept.count == 2 && !"\(kept)".contains("title"))
        lab.hold(true) // one answers later than the other: what is not told yet is not gone
        let again = CodeDesk(putAway: PutAway(kept) { kept = $0 }, [host, lab])
        again.run()
        #expect(await eventually { again.store.list.rows.count == 1 })
        #expect(tile(again) == nil && kept.count == 2)
        lab.hold(false)
        #expect(await eventually { again.waited.count == 1 && again.store.list.rows.count == 2 })
        #expect(tile(again) == nil && again.module.glance() == nil)
        host.say(mine: [])
        await pass(again)
        #expect(kept.map(\.id) == ["GitLab acme/rocket !7"], "gone from the answer, and forgotten")
        lab.say(.signedOut)
        await pass(again)
        #expect(kept.count == 1, "whoever is signed out does not say that it is gone")
        await again.stop()
    }

    /// The pointer finds the button on the tile, VoiceOver an action that is always there.
    @Test func voiceOverCanDoItToo() async throws {
        host.say(mine: [CodeDesk.item(1, "x", .failed)])
        let desk = CodeDesk(host), shell = desk.shell()
        defer { shell.surfaces.values.forEach { $0.remove() } }
        #expect(await eventually { desk.store.summary != nil })
        let surface = try #require(shell.surfaces[9]), panel = try #require(surface.panel)
        surface.handle(.clicked)
        func actions() -> [NSAccessibilityCustomAction] { panel.button("Build failed")?.value(forKey: "accessibilityCustomActions") as? [NSAccessibilityCustomAction] ?? [] }
        #expect(await eventually { actions().map(\.name) == ["Mark as Seen"] })
        _ = actions().first?.handler?()
        #expect(await eventually { desk.store.summary == nil && panel.button("Build failed") == nil })
    }
}
