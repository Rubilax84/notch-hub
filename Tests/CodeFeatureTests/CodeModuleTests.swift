import AppKit
@testable import CodeFeature
@testable import CodeHosts
import Foundation
@testable import HubKit
import HubStyle
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

@MainActor @Suite(.timeLimit(.minutes(1)))
struct CodeModuleTests {
    private let host = FakeHost()

    /// Whether the hub would leave the section out, asked of a real hub.
    private func isEmpty(_ desk: CodeDesk) -> Bool { ModuleHub([desk.module]).tiles.isEmpty }

    private func asked(_ desk: CodeDesk) async {
        desk.run()
        #expect(await eventually { !desk.waited.isEmpty })
    }

    @Test func keepsItsWordInEachOfItsStates() async {
        let nobody = CodeDesk()
        #expect(ModuleContract.breaches(of: nobody.module).isEmpty && isEmpty(nobody), "before it runs")
        await asked(nobody)
        #expect(ModuleContract.breaches(of: nobody.module).isEmpty && isEmpty(nobody), "without a host")
        await nobody.stop()

        let answers: [(CodeAnswer, isEmpty: Bool)] = [
            (.told(CodeReport(mine: [], asked: [], builds: [])), true), (.signedOut, true), (.silent, true), (.refused(until: nil), true),
            (.told(CodeReport(mine: [CodeDesk.item(1)], asked: [], builds: [])), false), (.told(CodeReport(mine: nil, asked: [], builds: [])), true),
            (.told(CodeReport(mine: [CodeDesk.item(1, "x", .failed)], asked: [CodeDesk.item(2, role: .reviewer)], builds: [CodeDesk.branch(.running)])), false),
        ]
        for (answer, expected) in answers {
            let desk = CodeDesk(host)
            host.hold(true)
            host.say(answer)
            desk.run()
            #expect(await eventually { host.asked > 0 })
            #expect(ModuleContract.breaches(of: desk.module).isEmpty && isEmpty(desk), "while it asks for the first time")
            host.hold(false)
            #expect(await eventually { !desk.waited.isEmpty })
            #expect(ModuleContract.breaches(of: desk.module).isEmpty && isEmpty(desk) == expected && desk.store.tidings.reviews.isEmpty, "\(answer)")
            await desk.stop()
        }

        host.say(.told(CodeReport(mine: [], asked: [], builds: [])))
        let news = CodeDesk(host)
        await asked(news)
        for count in [1, 40, 120] {
            host.say(mine: (1...count).map { CodeDesk.item($0, "x", .failed, commit: "\(count)") }, asked: [CodeDesk.item(1000, role: .reviewer)])
            let waits = news.waited.count
            news.pass(300)
            #expect(await eventually { news.waited.count > waits })
            #expect(news.module.glance()?.text == "\(min(count, 99))")
            #expect(ModuleContract.breaches(of: news.module).isEmpty && !isEmpty(news))
        }
        await news.stop()
    }

    @Test func endsWhenItIsTurnedOff() async {
        let desk = CodeDesk(host)
        #expect(await ModuleContract.endsWhenCancelled(desk.module))
        host.hold(true)
        let asking = CodeDesk(host)
        #expect(await ModuleContract.endsWhenCancelled(asking.module))
    }

    @Test func theWordsNameTheMostUrgentAndLeadToItsPage() async throws {
        host.say(.told(CodeReport(mine: [], asked: [], builds: [])))
        let desk = CodeDesk(host)
        await asked(desk)
        func look(_ mine: [CodeItem] = [], asked: [CodeItem] = [], builds: [CodeItem] = []) async -> Glance.Note? {
            host.say(mine: mine, asked: asked, builds: builds)
            let waits = desk.waited.count
            desk.pass(300)
            #expect(await eventually { desk.waited.count > waits })
            #expect(ModuleContract.breaches(of: desk.module).isEmpty)
            return desk.module.glance()?.note
        }
        #expect(await look([CodeDesk.item(1, "x", .running)]) == nil && desk.module.happenings().isEmpty, "work is no event")
        let review = CodeDesk.item(9, "Larger pictures", role: .reviewer, since: 7), lilac = await look(asked: [review])
        #expect(lilac?.title == "Larger pictures" && lilac?.state == "Review" && lilac?.color == Palette.lilac && lilac?.stays == false)
        #expect(desk.module.happenings().map(\.weight) == [.news] && desk.module.happenings()[0].time == .began((CodeDesk.start - 420).timeIntervalSince1970) && desk.module.happenings()[0].color == Palette.purple)
        let old = CodeDesk.item(2, "Older", .failed, ago: 60), late = CodeDesk.item(3, "Pay by card", .failed, ago: 5)
        let note = try #require(await look([old, late], asked: [review]))
        #expect(note.title == "Pay by card" && note.state == "To fix" && note.color == Palette.rose)
        #expect(desk.module.happenings().map(\.weight) == [.failure, .failure, .news] && Set(desk.module.happenings().map(\.what)).count == 3)
        #expect(desk.module.happenings()[0].time == .moved((CodeDesk.start - 300).timeIntervalSince1970))
        #expect(desk.module.openNote(note.id) && desk.opened.map(\.absoluteString) == ["https://example.org/3"])
        desk.canOpen = false
        #expect(!desk.module.openNote(note.id) && !desk.module.openNote("gone") && desk.opened.count == 2)
        #expect(await look(builds: [CodeDesk.branch(.failed)])?.title == "Build on main")
        let unlinked = CodeItem(id: .init(host: "GitHub", project: "acme/rocket", name: "#4"), title: "x", link: nil, commit: "c", changed: desk.now, build: CodeBuild(.failed, since: desk.now), request: nil)
        let silent = try #require(await look(builds: [unlinked]))
        #expect(!desk.module.openNote(silent.id) && desk.opened.count == 2)
        desk.module.section?.tiles().first?.putAway?()
        #expect(desk.module.happenings().isEmpty && desk.module.glance() == nil, "what is put away gives no light")
        await desk.stop()
    }

    @Test func theGlanceSaysHowManyAndNeverWhat() async throws {
        host.say(.told(CodeReport(mine: [], asked: [], builds: [])))
        let desk = CodeDesk(host)
        await asked(desk)
        func glance(_ mine: [CodeItem], asked: Int = 0) async -> Glance? {
            host.say(mine: mine, asked: (0..<asked).map { CodeDesk.item(1000 + $0, "secret", role: .reviewer) })
            let waits = desk.waited.count
            desk.pass(300)
            #expect(await eventually { desk.waited.count > waits })
            return desk.module.glance()
        }
        let conflict = CodeItem(
            id: .init(host: "GitHub", project: "acme/rocket", name: "#3"), title: "secret", link: nil, commit: "c", changed: desk.now, build: nil,
            request: CodeRequest(role: .author, isDraft: false, standing: .conflict)
        )
        #expect(await glance([CodeDesk.item(1)]) == nil)
        let asked = try #require(await glance([], asked: 2)), one = try #require(await glance([conflict], asked: 2))
        #expect(asked.urgency == .news && asked.color == Palette.lilac && asked.text == "2" && asked.label == "2 reviews requested" && asked.words == "2 reviews")
        #expect(one.urgency == .warning && one.color == Palette.rose && one.text == "1" && one.label == "1 request or build needs fixing" && one.words == "1 to fix")
        desk.store.markSeen()
        #expect(desk.module.glance() == one, "it still has to be fixed")
        #expect(await glance([conflict, CodeDesk.item(1, "secret", .failed)])?.label == "2 requests or builds need fixing")
        #expect(await glance((0..<120).map { CodeDesk.item($0, "secret", .failed) })?.text == "99")
        #expect(await glance([CodeDesk.item(1)]) == nil)
        for glance in [asked, one] { #expect(NSImage(systemSymbolName: glance.symbol, accessibilityDescription: nil) != nil) }
        await desk.stop()
    }

    @Test func whatIsOfLongAgoIsNotInTheClosedNotchAndHasNoColour() async throws {
        host.say(.told(CodeReport(mine: [], asked: [], builds: [])))
        let desk = CodeDesk(host), day = 24 * 60.0
        await asked(desk)
        host.say(mine: [CodeDesk.item(1, "Router", nil, .conflict, ago: 800 * day), CodeDesk.item(2, "Tyres", .failed, ago: 15 * day)], asked: [CodeDesk.item(3, role: .reviewer, ago: 40 * day)])
        desk.pass(300)
        #expect(await eventually { desk.store.list.rows.count == 3 })
        #expect(desk.module.glance() == nil)
        let summary = try #require(desk.store.summary)
        #expect(summary.kind == .rest && summary.counts.isEmpty)
        await desk.stop()
    }

    @Test func toOpenTheHubKeepsItFreshAndToCloseItIsToHaveSeenIt() async throws {
        let desk = CodeDesk(host)
        let shell = desk.shell()
        defer { shell.surfaces.values.forEach { $0.remove() } }
        #expect(await eventually { desk.waited == [300] })
        host.say(mine: [], asked: [CodeDesk.item(1, role: .reviewer)])
        desk.pass(300)
        #expect(await eventually { shell.surfaces[9]?.model.signal.glance?.text == "1" })
        shell.surfaces.values.forEach { $0.handle(.clicked) } // on both displays
        #expect(await eventually { desk.waited.last == 60 })
        #expect(host.asked == 2)
        shell.surfaces.values.forEach { $0.handle(.dismissed) }
        #expect(await eventually { shell.surfaces[9]?.model.signal.glance == nil })
        #expect(await eventually { desk.waited.last == 300 }, "and nobody looks any more")
    }

    /// Pressed as VoiceOver presses them.
    @Test func theTileLeadsToThePageAndARowToItsOwn() async throws {
        let desk = CodeDesk(host)
        let unlinked = CodeItem(
            id: .init(host: "GitHub", project: "acme/rocket", name: "#3"), title: "Unlinked", link: nil, commit: "c", changed: desk.now, build: nil,
            request: CodeRequest(role: .author, isDraft: false, standing: .conflict)
        )
        host.say(mine: [CodeDesk.item(1, "Paint", .failed), unlinked, CodeDesk.item(2, "Polish")], asked: [CodeDesk.item(4, "Look", role: .reviewer)])
        let shell = desk.shell()
        defer { shell.surfaces.values.forEach { $0.remove() } }
        #expect(await eventually { !desk.waited.isEmpty })
        let surface = try #require(shell.surfaces[9]), panel = try #require(surface.panel)
        surface.handle(.clicked)
        #expect(await eventually { panel.button("Conflict, Unlinked, rocket #3, ")  != nil }, "the newest of the broken")
        #expect(panel.button("Conflict, ")?.words?.hasSuffix(", 1 review requested") == true)
        #expect(!AccessibleTree(panel).words.contains("Conflict"), "nothing is read twice")
        #expect(await eventually { desk.waited.last == 60 }, "to see the tile is to look")

        panel.button("Conflict, ")?.press()
        #expect(await eventually { panel.button("Paint, Build failed, acme/rocket #1, ") != nil })
        try await Task.sleep(for: .milliseconds(600)) // the overview is gone
        #expect(desk.waited.last == 60 && host.asked == 1, "and so is to see the page")
        let words = AccessibleTree(panel).words
        for heading in ["Needs fixing", "Waiting for your review"] { #expect(words.contains(heading)) }
        #expect(!words.contains("Ready to merge") && !words.contains("Building now"), "a group with nothing in it is left out")
        #expect(words.contains { $0.hasPrefix("Unlinked, Conflict, ") } && panel.button("Unlinked, ") == nil, "nothing is behind it")

        #expect(panel.button("Polish") == nil)
        let fold = try #require(panel.button("Everything else, 1"))
        #expect(fold.value(forKey: "accessibilityValue") as? String == "Collapsed")
        fold.press()
        #expect(await eventually { panel.button("Polish, Open") != nil && panel.button("Everything else, 1")?.value(forKey: "accessibilityValue") as? String == "Expanded" })
        panel.button("Everything else, 1")?.press()
        #expect(await eventually { panel.button("Polish") == nil })

        desk.canOpen = false
        panel.button("Paint, ")?.press()
        #expect(await eventually { desk.opened.map(\.absoluteString) == ["https://example.org/1"] })
        #expect(surface.model.mode.isOpen, "there is nothing to leave it for")
        desk.canOpen = true
        panel.button("Paint, ")?.press()
        #expect(await eventually { desk.opened.count == 2 && !surface.model.mode.isOpen })
        #expect(await eventually { desk.waited.last == 300 }, "and nobody looks any more")
    }

    @Test func aPageWithNothingUrgentBeginsUnfoldedAndHasTheTroubles() async throws {
        let desk = CodeDesk(host)
        host.say(mine: [CodeDesk.item(2, "Polish")])
        let shell = desk.shell()
        defer { shell.surfaces.values.forEach { $0.remove() } }
        #expect(await eventually { !desk.waited.isEmpty })
        host.say(.silent)
        desk.pass(300)
        #expect(await eventually { !desk.store.troubles.isEmpty })
        let surface = try #require(shell.surfaces[9]), panel = try #require(surface.panel)
        surface.handle(.clicked)
        #expect(await eventually { panel.button("Open, Polish, ") != nil })
        #expect(panel.button("Open, ")?.words?.contains("answer") == false, "the tile has something better to tell")
        panel.button("Open, ")?.press()
        #expect(await eventually { panel.button("Polish, Open, acme/rocket #2, ") != nil })
        #expect(AccessibleTree(panel).words.contains("GitHub does not answer"))
    }

    @Test func anOpenTileFollowsWhatIsToldAndThePageNamesTheHosts() async throws {
        let lab = FakeHost("GitLab"), desk = CodeDesk(host, lab)
        host.say(mine: [CodeDesk.item(1, "Paint", .running)])
        lab.say(mine: [CodeDesk.item(7, "Pumps", .running, host: "GitLab", ago: 9)])
        let shell = desk.shell()
        defer { shell.surfaces.values.forEach { $0.remove() } }
        #expect(await eventually { desk.waited == [60] })
        let surface = try #require(shell.surfaces[9]), panel = try #require(surface.panel)
        surface.handle(.clicked)
        #expect(await eventually { panel.button("Building, Paint, ") != nil && desk.waited.count > 1 })
        var waits = 0
        while waits != desk.waited.count { // the opening and the look at the tile each begin a wait anew: time must not pass between them
            waits = desk.waited.count
            try await Task.sleep(for: .milliseconds(150))
        }
        func tint() -> Tint? { ModuleTile.code(desk.store)?.tint }
        #expect(tint() == CodeGroup.Kind.running.tint)
        host.say(mine: [CodeDesk.item(1, "Paint", .failed)])
        desk.pass(60)
        #expect(await eventually { panel.button("Build failed, Paint, ") != nil && panel.button("Building, ") == nil })
        #expect(tint() == .failure)
        panel.button("Build failed, ")?.press()
        #expect(await eventually { panel.button("Paint, Build failed, GitHub · acme/rocket #1, ") != nil && panel.button("Pumps, Building, GitLab · acme/rocket !7, ") != nil })
    }

    @Test func whenOnlyATroubleIsLeftTheTileTellsIt() async throws {
        let desk = CodeDesk(host)
        host.say(mine: [])
        let shell = desk.shell()
        defer { shell.surfaces.values.forEach { $0.remove() } }
        #expect(await eventually { !desk.waited.isEmpty })
        host.say(.silent)
        desk.pass(300)
        #expect(await eventually { !desk.store.troubles.isEmpty })
        let surface = try #require(shell.surfaces[9]), panel = try #require(surface.panel)
        surface.handle(.clicked)
        #expect(await eventually { panel.button("Code, GitHub does not answer") != nil })
        panel.button("Code, ")?.press()
        #expect(await eventually { panel.button("Back") != nil && AccessibleTree(panel).words.contains("GitHub does not answer") })
        #expect(panel.button("Everything else") == nil)
    }
}

@MainActor
struct CodeTileTests {
    private let now = CodeDesk.start, locale = Locale(identifier: "en_GB")
    private func list(_ items: CodeItem...) -> CodeList {
        var book = CodeBook()
        book.hear(CodeReport(mine: items, asked: [], builds: []), from: CodeLogin(host: "GitHub"))
        return CodeList(book.rows(at: now))
    }

    @Test func hasTheColourOfTheMostUrgent() throws {
        let rest = CodeDesk.item(1), running = CodeDesk.item(2, "x", .running), ready = CodeDesk.item(3, "x", .passed, .ready)
        let asked = CodeDesk.item(4, role: .reviewer), failed = CodeDesk.item(5, "x", .failed)
        let kinds = [list(rest), list(rest, running), list(rest, running, ready), list(rest, running, ready, asked), list(rest, running, ready, asked, failed)]
            .map { CodeSummary($0, troubles: [CodeLogin(host: "GitLab"): .silent])?.kind }
        #expect(kinds == [.rest, .running, .ready, .asked, .broken])
        #expect(CodeGroup.Kind.broken.tint == .failure)
        for one in CodeGroup.Kind.allCases { #expect(CodeGroup.Kind.allCases.filter { $0.tint == one.tint } == [one]) }
    }

    @Test func countsWhatWaitsAndLeavesOutNothing() throws {
        let one = try #require(CodeSummary(list(CodeDesk.item(1, "Paint", .failed), CodeDesk.item(2, role: .reviewer), CodeDesk.item(3, "x", .passed, .ready)), troubles: [:]))
        #expect(one.counts.map(\.kind) == [.asked, .ready] && one.counts.map(\.number) == [1, 1])
        #expect(one.spoken(at: now, locale: locale) == "Build failed, Paint, rocket #1, 5 min ago, 1 review requested, 1 ready to merge")
        let ready = try #require(CodeSummary(list(CodeDesk.item(3, "Wings", .passed, .ready)), troubles: [:]))
        #expect(ready.counts.isEmpty && ready.spoken(at: now, locale: locale) == "Ready to merge, Wings, rocket #3, Updated 5 min ago", "it is not said twice")
        let two = try #require(CodeSummary(list(CodeDesk.item(3, "Wings", .passed, .ready), CodeDesk.item(4, "x", .passed, .ready)), troubles: [:]))
        #expect(two.counts.map(\.number) == [2])
        let reviews = try #require(CodeSummary(CodeList((1...120).map { CodeRow(CodeDesk.item($0, role: .reviewer), at: now) }), troubles: [:]))
        #expect(reviews.counts.map(\.spoken) == ["120 reviews requested"])
        #expect(try #require(CodeSummary(list(CodeDesk.branch(.failed)), troubles: [:])).counts.isEmpty)
    }

    @Test func tellsATroubleOnlyWhenThereIsNothingElse() throws {
        let troubles = [CodeLogin(host: "GitLab"): CodeTrouble.silent, CodeLogin(host: "GitHub"): .refused]
        #expect(CodeSummary(list(), troubles: [:]) == nil)
        let alone = try #require(CodeSummary(list(), troubles: troubles))
        #expect(alone.kind == .rest && alone.spoken(at: now) == "Code, GitHub asks to wait before asking again, GitLab does not answer")
        let row = try #require(CodeSummary(list(CodeDesk.branch(.passed)), troubles: troubles))
        #expect(row.spoken(at: now, locale: locale) == "Build passed, main, moon, 5 min ago")
    }

    @Test func wordsCanBeReadInEachColour() {
        for kind in CodeGroup.Kind.allCases {
            for color in [kind.color, .white] { #expect(Contrast.least(color, on: kind.tint) >= Contrast.enough, "\(kind): \(Contrast.least(color, on: kind.tint))") }
            #expect(Contrast.leastQuiet(on: kind.tint) >= Contrast.enough, "\(kind): \(Contrast.leastQuiet(on: kind.tint))")
        }
        #expect(Set(CodeGroup.Kind.allCases.map(\.color)).count == 5 && Set(CodeGroup.Kind.allCases.map(\.plate)).count == 5)
    }
}

@MainActor
struct CodeWordsTests {
    private let now = CodeDesk.start
    private func row(_ item: CodeItem) -> CodeRow { CodeRow(item, at: now) }

    @Test func everyStateHasItsOwnWordsAndASymbolThatExists() {
        let states = CodeState.allCases, kinds = CodeGroup.Kind.allCases
        for symbol in states.map(\.symbol) + kinds.map(\.symbol) + [CodeNotes.symbol] {
            #expect(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil, "\(symbol)")
        }
        #expect(Set(states.map(\.symbol)).count == states.count && Set(states.map(\.title)).count == states.count)
        #expect(Set(kinds.map(\.symbol)).count == kinds.count && Set(kinds.map(\.title)).count == kinds.count)
        #expect(states.filter { $0.kind.color == Palette.green } == [.ready], "green only for what is good for certain")
    }

    @Test func aHeadingThatSaysItAllIsNotRepeatedInItsRows() {
        #expect(CodeGroup.Kind.allCases.filter(\.saysItAll) == [.asked, .ready, .running])
    }

    @Test func tellsWhereItIs() {
        #expect(row(CodeDesk.item(7)).place(withHost: false) == "acme/rocket #7" && row(CodeDesk.item(7, host: "GitLab")).place(withHost: true) == "GitLab · acme/rocket !7")
        #expect(row(CodeDesk.branch(.failed)).place(withHost: false) == "acme/moon" && row(CodeDesk.branch(.failed)).place(withHost: true) == "GitHub · acme/moon")
        #expect(row(CodeDesk.item(7)).shortPlace == "rocket #7" && row(CodeDesk.branch(.failed, project: "a/b/moon")).shortPlace == "moon")
        #expect(row(CodeDesk.item(7, project: "")).shortPlace == " #7", "whatever a host may say")
    }

    @Test func saysAllOfARowAloud() {
        let locale = Locale(identifier: "en_GB")
        #expect(row(CodeDesk.item(7, "Paint", .running)).spoken(withHost: true, at: now, locale: locale) == "Paint, Building, GitHub · acme/rocket #7, Updated 5 min ago")
        #expect(row(CodeDesk.item(7, "Paint", .failed)).spoken(withHost: false, at: now, locale: locale) == "Paint, Build failed, acme/rocket #7, 5 min ago")
    }

    @Test func tellsHowLongAgo() {
        let locale = Locale(identifier: "en_GB")
        func time(_ item: CodeItem) -> String { row(item).status.time(at: now, locale: locale) }
        #expect(time(CodeDesk.item(1, "x", .failed, ago: 0.9)) == "Just now" && time(CodeDesk.item(1, "x", .failed, ago: -5)) == "Just now")
        #expect(time(CodeDesk.item(1, "x", .failed, ago: 20)) == "20 min ago")
        #expect(time(CodeDesk.item(1, role: .reviewer, ago: 1, since: 120)) == "2 hr ago", "the review was asked then, whatever was written since")
    }

    /// Beside a word such as "Conflict" a bare time would be taken for the time of that.
    @Test func aTimeThatIsNotThatOfTheStateIsCalledWhatItIs() {
        let locale = Locale(identifier: "en_GB")
        for item in [CodeDesk.item(1, "x", .passed, .conflict, ago: 20), CodeDesk.item(1, "x", .passed, .ready, ago: 20), CodeDesk.item(1, role: .reviewer, ago: 20)] {
            #expect(row(item).status.time(at: now, locale: locale) == "Updated 20 min ago")
        }
        #expect(row(CodeDesk.item(1, "x", .passed, .conflict, ago: 0.5)).status.time(at: now, locale: locale) == "Updated just now")
    }

    @Test func notesNameTheLogin() {
        let lines = CodeNotes([
            CodeLogin(host: "GitLab"): .silent, CodeLogin(host: "GitHub", profile: "work"): .refused, CodeLogin(host: "GitHub"): .partial, CodeLogin(host: "GitLab", profile: "old"): .signedOut,
        ]).lines
        #expect(lines == ["GitHub (work) asks to wait before asking again", "GitHub told only a part", "GitLab (old): signed out", "GitLab does not answer"])
        #expect(CodeNotes([:]).lines.isEmpty)
    }
}
