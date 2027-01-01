import AppKit
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

@MainActor @Suite(.timeLimit(.minutes(1)))
struct SurfaceWindowTests {
    /// Counts how often what is in the window is given its place.
    private final class Places { var count = 0 }

    private struct Counted: Layout {
        let places: Places
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { proposal.replacingUnspecifiedDimensions() }
        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            MainActor.assumeIsolated { places.count += 1 }
            subviews.forEach { $0.place(at: bounds.origin, proposal: proposal) }
        }
    }

    @Observable final class Words { var text = "one" }

    private struct Content: View {
        let words: Words, places: Places
        var body: some View { Counted(places: places) { Text(words.text) } }
    }

    /// Far from every display, so that a test run shows nothing.
    private let small = CGRect(x: -19400, y: -19100, width: 200, height: 40), large = CGRect(x: -19500, y: -19460, width: 400, height: 400)

    private func make(_ words: Words = Words(), _ places: Places = Places()) -> SurfaceWindow {
        SurfaceWindow(content: Content(words: words, places: places), frame: small, shrinkDelay: .milliseconds(30))
    }

    @Test func growsAtOnceAndIsLaidOutThen() throws {
        let places = Places(), window = make(Words(), places), before = places.count
        window.fit(to: large)
        #expect(window.panel?.frame == large && places.count > before)
        window.remove()
    }

    /// Each change of a signal asks for it. Laid out at once what is new in the window would be laid out twice.
    @Test func withTheSameFrameThereIsNothingToDo() throws {
        let words = Words(), places = Places(), window = make(words, places)
        window.panel?.contentView?.layoutSubtreeIfNeeded()
        let before = places.count
        for isAtOnce in [false, true] {
            words.text += " more"
            window.fit(to: small, atOnce: isAtOnce)
        }
        #expect(places.count == before && window.panel?.frame == small)
        window.remove()
    }

    @Test func aFrameItHasAgainIsNotTakenAwayLater() async throws {
        let window = make(), other = make()
        window.fit(to: large)
        other.fit(to: large)
        window.fit(to: small)
        window.fit(to: large)
        other.fit(to: small) // it shrinks later than the first would have
        #expect(other.panel?.frame == large)
        #expect(await eventually { other.panel?.frame == small } && window.panel?.frame == large)
        window.remove()
        other.remove()
    }

    /// Each light is a window of its own, and AppKit holds on to one for as long as it is animated: with the displays asleep that is until they wake.
    /// Here an animation without an end stands for that.
    @Test(arguments: [false, true]) func aWindowThatHasFadedAwayIsLetGo(hasFadedIn: Bool) async throws {
        final class Weak { weak var panel: NotchPanel? }
        let last = Weak()
        autoreleasepool {
            let panel = NotchPanel(view: NSView())
            last.panel = panel
            panel.setFrame(small, display: true)
            panel.orderFrontRegardless()
            if hasFadedIn { panel.fadeIn() }
            panel.fadeAway()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 1000
                panel.animator().alphaValue = 0.5
            }
        }
        #expect(last.panel != nil)
        #expect(await eventually { last.panel == nil })
    }
}
