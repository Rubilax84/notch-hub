@testable import NotchHub
import SessionOpening
import Synchronization
import Testing

/// A terminal of which only the consent matters. It is never to ask the user.
final class FakeTabs: TerminalTabs {
    let app = "com.googlecode.iterm2", name = "iTerm"
    private let state: Mutex<Consent>
    init(_ consent: Consent) { state = Mutex(consent) }

    func turn(_ consent: Consent) { state.withLock { $0 = consent } }
    func consent(of processID: Int32, asks: Bool) -> Consent {
        if asks { Issue.record("the settings ask the user") }
        return state.withLock { $0 }
    }
    func choose(_ terminal: String, in processID: Int32, until end: ContinuousClock.Instant) -> TabSearch { .notThere }
}

@MainActor
struct TabAccessTests {
    @Test func tellsWhatIsRefusedAndNoMore() async {
        let tabs = FakeTabs(.undecided), access = TabAccess([tabs]) { $0 == tabs.app ? 77 : nil }
        #expect(access.refused == [])
        for (consent, refused) in [(.undecided, []), (.refused, ["iTerm"]), (.refused, ["iTerm"]), (.unknown, ["iTerm"]), (.given, []), (.unknown, []), (.refused, ["iTerm"]), (.undecided, [])] as [(Consent, [String])] {
            tabs.turn(consent)
            await access.look()
            #expect(access.refused == refused, "\(consent)")
        }
    }

    @Test func ofAnAppThatDoesNotRunNothingIsAsked() async {
        var isRunning = true
        let access = TabAccess([FakeTabs(.refused)]) { _ in isRunning ? 77 : nil }
        await access.look()
        isRunning = false
        await access.look()
        #expect(access.refused == ["iTerm"], "it was so when it ran")
        let other = TabAccess([FakeTabs(.refused)]) { _ in nil }
        await other.look()
        #expect(other.refused == [])
    }

    @Test func aClickChoosesTheTabInTheseTerminals() {
        #expect([any TerminalTabs].known.map(\.app) == ["com.googlecode.iterm2", "com.apple.Terminal", "com.mitchellh.ghostty"])
    }
}
