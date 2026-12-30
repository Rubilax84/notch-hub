import AppKit
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

@MainActor @Suite(.serialized, .timeLimit(.minutes(1)))
struct PointingHandTests {
    private final class Log { var hands: [Bool] = [] }
    private let log = Log()
    private let note = Glance.Note(id: "n", title: "Checkout tests", state: "Waiting", color: .orange, stays: true)

    private func signal(_ note: Glance.Note?) -> HubSignal {
        HubSignal(title: "Hub", glance: Glance(urgency: .waiting, symbol: "hand.raised.fill", color: .orange, text: "1", words: "1 waiting", label: "1", note: note, progress: nil), happenings: [])
    }

    private func make() -> SurfaceController {
        SurfaceController(
            screen: Report.notches[0].screen, surface: .notch(Report.notches[0].hole), signal: signal(note), onChange: { _, _ in },
            showHand: { [log] in log.hands.append($0) }
        ) { _, _ in Text("Content") }
    }

    /// Against the real window server, for a moment: this process is never the app in use either.
    @Test(.disabled("unstable: the pointer of the real screen belongs to whichever program is under it")) func aProgramThatIsNotInUseShowsIt() async throws {
        let hand = try #require(PointingHand())
        defer { hand.show(false) }
        #expect(!NSApplication.shared.isActive)
        hand.show(true)
        #expect(await eventually(tries: 500) { NSCursor.currentSystem?.hotSpot == NSCursor.pointingHand.hotSpot })
        hand.show(false)
        #expect(await eventually(tries: 500) { NSCursor.currentSystem?.hotSpot != NSCursor.pointingHand.hotSpot })
    }

    @Test(arguments: ["/nowhere", "/usr/lib/libSystem.B.dylib"]) func withoutTheFunctionTheArrowStays(library: String) {
        #expect(PointingHand(library: library) == nil)
    }

    @Test func itComesAndGoesOnce() {
        let surface = make()
        defer { surface.remove() }
        surface.pointer(isInside: true)
        #expect(log.hands == [], "beside the words")
        surface.pointer(isOnWords: true)
        surface.pointer(isOnWords: true)
        #expect(log.hands == [true])
        surface.pointer(isOnWords: false)
        surface.pointer(isInside: false)
        #expect(log.hands == [true, false], "another app's pointer is left alone")
    }

    /// SwiftUI doesn't always say that the pointer has left what is gone.
    @Test(arguments: ["left", "opened", "no words", "removed"]) func itNeverStays(because: String) {
        let surface = make()
        defer { surface.remove() }
        surface.pointer(isInside: true)
        surface.pointer(isOnWords: true)
        switch because {
        case "left": surface.pointer(isInside: false)
        case "opened": surface.handle(.pointerRested)
        case "no words": surface.update(screen: Report.notches[0].screen, surface: surface.model.surface, signal: signal(nil))
        default: surface.remove()
        }
        #expect(log.hands == [true, false])
    }

    @Test func itStaysWhileTheWordsOnlyChange() {
        let surface = make()
        defer { surface.remove() }
        surface.pointer(isOnWords: true)
        surface.update(screen: Report.notches[0].screen, surface: surface.model.surface, signal: signal(.init(id: "m", title: "Shop", state: "Done", color: .green)))
        #expect(log.hands == [true])
    }

    @Test func theOpenHubHasNone() {
        let surface = make()
        defer { surface.remove() }
        surface.handle(.clicked)
        surface.pointer(isOnWords: true)
        #expect(log.hands == [])
    }
}
