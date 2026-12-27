import AppKit
@testable import CodeFeature
@testable import CodeHosts
import Foundation
import HubKit
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

@MainActor @Suite(.timeLimit(.minutes(1)))
struct CodeModuleTests {
    private let host = FakeHost()

    /// Whether the hub would leave the section out, asked of a real hub.
    private func isEmpty(_ desk: CodeDesk) -> Bool { ModuleHub([desk.module]).signal.title != "Code" }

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
            (.told(CodeReport(mine: [CodeDesk.item(1)], asked: [], builds: [])), false), (.told(CodeReport(mine: nil, asked: [], builds: [])), false),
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
            #expect(ModuleContract.breaches(of: desk.module).isEmpty && isEmpty(desk) == expected && Glance(desk.store.tidings) == nil, "\(answer)")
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
            #expect(news.store.tidings.failures.count == count)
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

    @Test func theGlanceSaysHowManyAndNeverWhat() throws {
        func glance(failed: Int, asked: Int) -> Glance? {
            var tidings = CodeTidings()
            let items = (0..<failed).map { CodeDesk.item($0, "secret", .failed) } + (0..<asked).map { CodeDesk.item(100 + $0, "secret", role: .reviewer) }
            tidings.hear(items, of: items, isOld: false, at: CodeDesk.start)
            return Glance(tidings)
        }
        #expect(glance(failed: 0, asked: 0) == nil)
        let failed = try #require(glance(failed: 1, asked: 0)), asked = try #require(glance(failed: 0, asked: 2)), both = try #require(glance(failed: 2, asked: 1))
        #expect(failed.urgency == .news && failed.color == .red && failed.text == "1" && failed.label == "1 build failed")
        #expect(asked.urgency == .news && asked.color == .orange && asked.text == "2" && asked.label == "2 reviews requested")
        #expect(both.symbol == failed.symbol && both.text == "3" && both.label == "2 builds failed, 1 review requested")
        #expect(glance(failed: 100, asked: 0)?.text == "99")
    }

    @Test func toOpenTheHubKeepsItFreshAndToCloseItIsToHaveSeenIt() async throws {
        let desk = CodeDesk(host)
        let shell = desk.shell()
        defer { shell.surfaces.values.forEach { $0.remove() } }
        #expect(await eventually { desk.waited == [300] })
        host.say(mine: [CodeDesk.item(1, "x", .failed)])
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
    @Test func aRowOpensItsPageAndTheOthersUnfold() async throws {
        let desk = CodeDesk(host)
        host.say(mine: [CodeDesk.item(1, "Paint", .failed), CodeDesk.item(2, "Polish")])
        let shell = desk.shell()
        defer { shell.surfaces.values.forEach { $0.remove() } }
        #expect(await eventually { !desk.waited.isEmpty })
        let surface = try #require(shell.surfaces[9])
        surface.handle(.clicked)
        func button(_ words: String) -> NSObject? { surface.panel.map(AccessibleButtons.init)?.first(with: words) }
        #expect(await eventually { button("Paint") != nil })
        let row = try #require(button("Paint"))
        for words in ["Build failed", "acme/rocket #1"] { #expect((row.value(forKey: "accessibilityLabel") as? String)?.contains(words) == true) }
        #expect(button("Polish") == nil)
        AccessibleButtons.press(try #require(button("1 more")))
        #expect(await eventually { button("Polish") != nil })

        desk.canOpen = false
        AccessibleButtons.press(row)
        #expect(await eventually { desk.opened.map(\.absoluteString) == ["https://example.org/1"] })
        #expect(surface.model.mode.isOpen, "there is nothing to leave it for")
        desk.canOpen = true
        AccessibleButtons.press(row)
        #expect(await eventually { desk.opened.count == 2 && !surface.model.mode.isOpen })
    }
}

/// The buttons of a window as VoiceOver finds them.
@MainActor
struct AccessibleButtons {
    private let all: [NSObject]

    init(_ panel: NSPanel) {
        // SwiftUI describes itself only to someone who asks for more than the usual. The call is old, and has no successor.
        NSApplication.shared.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: true, with: "AXEnhancedUserInterface")
        panel.contentView?.layoutSubtreeIfNeeded()
        all = (panel.contentView.map { Self.below($0, 0) } ?? []).filter { $0.value(forKey: "accessibilityRole") as? String == "AXButton" }
    }

    func first(with words: String) -> NSObject? { all.first { ($0.value(forKey: "accessibilityLabel") as? String)?.contains(words) == true } }

    static func press(_ button: NSObject) { button.perform(#selector(NSAccessibilityElement.accessibilityPerformPress)) }

    private static func below(_ element: NSObject, _ depth: Int) -> [NSObject] {
        guard depth < 40, element.responds(to: #selector(NSAccessibilityElement.accessibilityChildren)) else { return [] }
        return [element] + (element.value(forKey: "accessibilityChildren") as? [NSObject] ?? []).flatMap { below($0, depth + 1) }
    }
}

@MainActor
struct CodeWordsTests {
    private let now = CodeDesk.start
    private func row(_ item: CodeItem) -> CodeRow { CodeRow(item, at: now) }

    @Test func everyStateHasItsOwnWordsAndASymbolThatExists() {
        for state in CodeState.allCases { #expect(NSImage(systemSymbolName: state.symbol, accessibilityDescription: nil) != nil, "\(state)") }
        #expect(Set(CodeState.allCases.map(\.symbol)).count == CodeState.allCases.count && Set(CodeState.allCases.map(\.title)).count == CodeState.allCases.count)
        #expect(CodeState.allCases.filter { $0.color == .green } == [.ready], "green only for what is good for certain")
        #expect(CodeState.allCases.filter { $0.color == .red } == [.failed])
        #expect(CodeState.allCases.filter { $0.color == .orange } == [.changesRequested, .conflict, .reviewAsked])
    }

    @Test func tellsWhereItIs() {
        #expect(row(CodeDesk.item(7)).place(withHost: false) == "acme/rocket #7" && row(CodeDesk.item(7, host: "GitLab")).place(withHost: true) == "GitLab · acme/rocket !7")
        #expect(row(CodeDesk.branch(.failed)).place(withHost: false) == "acme/moon" && row(CodeDesk.branch(.failed)).place(withHost: true) == "GitHub · acme/moon")
    }

    @Test func tellsHowLongAgo() {
        let locale = Locale(identifier: "en_GB")
        #expect(row(CodeDesk.item(1, ago: 0.9)).time(at: now, locale: locale) == "Just now" && row(CodeDesk.item(1, ago: -5)).time(at: now, locale: locale) == "Just now")
        #expect(row(CodeDesk.item(1, ago: 20)).time(at: now, locale: locale) == "20 min ago")
    }

    @Test func notesNameTheLogin() {
        let lines = CodeNotes([
            CodeLogin(host: "GitLab"): .silent, CodeLogin(host: "GitHub", profile: "work"): .refused, CodeLogin(host: "GitHub"): .partial,
        ]).lines
        #expect(lines == ["GitHub (work) asks to wait before asking again", "GitHub told only a part", "GitLab does not answer"])
        #expect(CodeNotes([:]).lines.isEmpty)
    }
}
