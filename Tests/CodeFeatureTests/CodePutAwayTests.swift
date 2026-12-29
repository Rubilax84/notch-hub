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
        #expect(desk.store.list.groups.last?.rows.map(\.state) == [.failed, .changesRequested], "as what they are")
        tile(desk)?.putAway?()
        #expect(tile(desk) == nil && ModuleContract.breaches(of: desk.module).isEmpty, "nothing is left that wants anything")
        await desk.stop()
    }

    @Test func onlyWhatWantsSomethingCanBePutAway() async {
        for item in [CodeDesk.item(1, "x", .passed, .ready), CodeDesk.item(1, "x", .running), CodeDesk.item(1), CodeDesk.item(1, "x", .failed, ago: 15 * 24 * 60)] {
            host.say(mine: [item])
            let desk = await start()
            #expect(tile(desk) != nil && tile(desk)?.putAway == nil, "\(item)")
            await desk.stop()
        }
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
    @Test func whileItsHostDoesNotKnowNothingIsForgotten() async throws {
        host.say(mine: [CodeDesk.item(1, "x", .passed, .conflict)])
        let desk = await start()
        tile(desk)?.putAway?()
        for standing in [CodeRequest.Standing.unknown, .conflict] {
            host.say(mine: [CodeDesk.item(1, "x", .passed, standing)])
            await pass(desk)
        }
        #expect(tile(desk) == nil)
        for standing in [CodeRequest.Standing.open, .conflict] {
            host.say(mine: [CodeDesk.item(1, "x", .passed, standing)])
            await pass(desk)
        }
        #expect(front(desk) == "#1", "it was mended, and is broken again")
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
