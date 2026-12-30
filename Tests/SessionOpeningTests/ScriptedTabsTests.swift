import CoreServices
import Foundation
@testable import SessionOpening
import Testing

/// What all terminals have in common, tried with iTerm.
struct ScriptedTabsTests {
    private func search(_ terminal: String, _ iTerm: FakeITerm, seconds: Double = 60) -> TabSearch {
        ScriptedTabs(ITermScript(), iTerm).choose(terminal, in: 4711, until: .now + .seconds(seconds))
    }

    private func usual(isMinimised: Bool = false) -> FakeITerm {
        FakeITerm([
            .init(id: 31, tabs: [[("a", "/dev/ttys001")], [("b", nil), ("c", "/dev/ttys003")]], isMinimised: isMinimised),
            .init(id: 12, tabs: [[("d", "/dev/ttys030")]]), .init(id: 13, tabs: []),
        ])
    }

    @Test func showsTheSplitInItsTabInItsWindow() {
        let iTerm = usual()
        #expect(search("/dev/ttys003", iTerm) == .chosen && iTerm.told == ["tab 2", "session c", "window 31"])
        #expect(iTerm.processes == [4711], "to the process that runs, and so never to an app that would have to be started")
    }

    @Test func aMinimisedWindowComesBackFirst() {
        let iTerm = usual(isMinimised: true)
        #expect(search("/dev/ttys001", iTerm) == .chosen && iTerm.told == ["window 31 minimised false", "tab 1", "session a", "window 31"])
    }

    /// As in `tmux`: the terminal of the session is one of `tmux`, and no tab has it. "/dev/ttys03" is not "/dev/ttys030".
    @Test(arguments: ["/dev/ttys099", "/dev/ttys03", ""]) func aTerminalThatNoTabHasChangesNothing(terminal: String) {
        let iTerm = usual()
        #expect(search(terminal, iTerm) == .notThere && iTerm.told == [])
    }

    @Test func withoutWindowsThereIsNothing() {
        #expect(search("/dev/ttys001", FakeITerm([])) == .notThere)
    }

    @Test func twoWithOneTerminalAreNotChosenBetween() {
        let iTerm = usual()
        iTerm.windows[1].tabs.append([("e", "/dev/ttys001")])
        #expect(search("/dev/ttys001", iTerm) == .ambiguous && iTerm.told == [])
    }

    @Test func aSessionWithoutItsTabIsNotChosen() {
        let iTerm = usual()
        iTerm.isBare = true
        #expect(search("/dev/ttys001", iTerm) == .notThere && iTerm.told == [])
    }

    @Test func aSessionThatIsGoneMeanwhileHidesNoOther() {
        let iTerm = usual()
        iTerm.refused = { $0 == "a" ? Int32(errAENoSuchObject) : nil }
        #expect(search("/dev/ttys003", iTerm) == .chosen)
        iTerm.refused = { _ in Int32(errAENoSuchObject) }
        #expect(search("/dev/ttys003", iTerm) == .notThere)
    }

    /// Asked for the sessions, for a terminal, and told to show the tab.
    @Test(arguments: [0, 2, 6]) func anEventThatDoesNotGetThereEndsIt(number: Int) {
        let iTerm = usual()
        iTerm.undelivered = { $0 == number ? Int(errAEEventNotPermitted) : nil }
        #expect(search("/dev/ttys003", iTerm) == .failed(Int(errAEEventNotPermitted)) && iTerm.asked == number + 1 && iTerm.told == [])
        iTerm.undelivered = { _ in errAETimeout }
        #expect(search("/dev/ttys003", iTerm) == .late)
    }

    @Test func allEventsTogetherHaveOneEnd() {
        let iTerm = usual()
        #expect(search("/dev/ttys003", iTerm, seconds: 0) == .late && iTerm.asked == 0, "not even asked")
        iTerm.undelivered = { if $0 == 1 { Thread.sleep(forTimeInterval: 0.3) }; return nil }
        #expect(search("/dev/ttys003", iTerm, seconds: 0.2) == .late && iTerm.asked == 2 && iTerm.told == [])
        #expect(iTerm.times[0] <= 0.2 && iTerm.times[1] < iTerm.times[0])
    }

    @Test func consentIsWhatMacOSSays() {
        #expect(ScriptedTabs(ITermScript(), FakeITerm([])).consent(of: 1, asks: false) == .undecided && ScriptedTabs(ITermScript(), FakeITerm([])).consent(of: 1, asks: true) == .given)
        let words: [(Int, Consent)] = [(0, .given), (errAEEventNotPermitted, .refused), (-1744, .undecided), (procNotFound, .unknown), (-1, .unknown)]
        for (number, consent) in words { #expect(Consent(OSStatus(number)) == consent) }
    }
}

struct TerminalAppTests {
    private func search(_ terminal: String, _ app: FakeTerminalApp) -> TabSearch { ScriptedTabs(TerminalAppScript(), app).choose(terminal, in: 4711, until: .now + .seconds(60)) }

    @Test func bringsTheTabForwardAndThenItsWindow() {
        let app = FakeTerminalApp([.init(id: 7, tabs: []), .init(id: 8, tabs: ["/dev/ttys001", "/dev/ttys002"]), .init(id: 9, tabs: ["/dev/ttys003"], isMinimised: true)])
        #expect(search("/dev/ttys002", app) == .chosen && app.told == ["tab 2 of 8 tbsl true", "window 8 pisf true"])
        app.told = []
        #expect(search("/dev/ttys003", app) == .chosen && app.told == ["window 9 pmnd false", "tab 1 of 9 tbsl true", "window 9 pisf true"])
        #expect(search("/dev/ttys009", app) == .notThere && app.told.count == 3)
    }

    @Test func aTabWithoutItsWindowIsNotChosen() {
        let app = FakeTerminalApp([.init(id: 8, tabs: ["/dev/ttys001"])])
        app.isBare = true
        #expect(search("/dev/ttys001", app) == .notThere && app.told == [])
    }
}

struct GhosttyTests {
    private func search(_ terminal: String, _ app: FakeGhostty) -> TabSearch { ScriptedTabs(GhosttyScript(), app).choose(terminal, in: 4711, until: .now + .seconds(60)) }

    @Test func tellsTheVerySplitToTakeTheFocus() {
        let app = FakeGhostty([("A-1", "/dev/ttys001"), ("B-2", "/dev/ttys002")])
        #expect(search("/dev/ttys002", app) == .chosen && app.told == ["focus B-2"])
        #expect(search("/dev/ttys003", app) == .notThere && app.told == ["focus B-2"])
    }

    /// Before 1.4 it does not know `tty`; with scripting turned off in its settings it tells of nothing.
    @Test func oneThatDoesNotTellItsTerminalsIsLeftAlone() {
        let old = FakeGhostty([("A-1", "/dev/ttys001")]), silent = FakeGhostty([])
        old.refused = { _ in Int32(errAENoSuchObject) }
        #expect(search("/dev/ttys001", old) == .notThere && search("/dev/ttys001", silent) == .notThere && old.told == [] && silent.told == [])
    }

    @Test func whatIsNoTerminalIsNotTold() {
        let app = FakeGhostty([("A-1", "/dev/ttys001")])
        app.kind = "Gtab"
        #expect(search("/dev/ttys001", app) == .notThere && app.told == [])
    }
}

struct KnownTerminalsTests {
    @Test func eachIsFoundByItsOwnApp() {
        let known = [ScriptedTabs.iTerm, .terminal, .ghostty]
        #expect(known.map(\.app) == ["com.googlecode.iterm2", "com.apple.Terminal", "com.mitchellh.ghostty"] && known.map(\.name) == ["iTerm", "Terminal", "Ghostty"])
    }
}
