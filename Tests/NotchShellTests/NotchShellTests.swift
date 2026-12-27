import CoreGraphics
@testable import NotchShell
import SwiftUI
import Testing

private let notch = CGSize(width: 185, height: 32)
private let macBook = Screen(id: 1, frame: CGRect(x: 0, y: 0, width: 1512, height: 982), notch: notch)
private let external = Screen(id: 2, frame: CGRect(x: -557, y: 982, width: 2560, height: 1440), notch: nil)

struct PlacementPolicyTests {
    @Test func aQuietHubIsOnlyInTheNotch() {
        #expect(PlacementPolicy.place(on: [macBook, external], state: .quiet) == [1: .notch(notch)])
        #expect(PlacementPolicy.place(on: [external], state: .quiet).isEmpty)
    }

    @Test(arguments: [HubSignal.State.working, .finished, .waiting])
    func aBusyHubIsOnEveryDisplay(state: HubSignal.State) {
        #expect(PlacementPolicy.place(on: [macBook, external], state: state) == [1: .notch(notch), 2: .capsule])
    }
}

struct CoveredDisplaysTests {
    private let display = CGRect(x: -557, y: -1440, width: 2560, height: 1440)

    @Test func aFullScreenAppHidesTheCapsuleButNotTheNotch() {
        var (inner, outer) = (macBook, external)
        inner.isCovered = true
        outer.isCovered = true
        #expect(PlacementPolicy.place(on: [inner, outer], state: .waiting) == [1: .notch(notch)])
    }

    @Test func onlyAWindowAtTheVeryTopCovers() {
        #expect(CoveredDisplays.isCovered(display, by: [display]))
        #expect(CoveredDisplays.isCovered(display, by: [CGRect(x: -557, y: -1440, width: 2560, height: 68)])) // a toolbar in its own window
        #expect(!CoveredDisplays.isCovered(display, by: [CGRect(x: -557, y: -1410, width: 2560, height: 1410)])) // as large as the menu bar lets it
        #expect(!CoveredDisplays.isCovered(display, by: [CGRect(x: 0, y: 0, width: 1512, height: 982)])) // on the other display
        #expect(!CoveredDisplays.isCovered(display, by: []))
    }
}

struct NotchModeReducerTests {
    @Test(arguments: [
        (NotchMode.collapsed, NotchEvent.pointerRested, NotchMode.peeking), (.collapsed, .pointerLeft, .collapsed),
        (.collapsed, .clicked, .pinned), (.collapsed, .clickedElsewhere, .collapsed), (.collapsed, .dismissed, .collapsed),
        (.peeking, .pointerRested, .peeking), (.peeking, .pointerLeft, .collapsed),
        (.peeking, .clicked, .pinned), (.peeking, .clickedElsewhere, .collapsed), (.peeking, .dismissed, .collapsed),
        (.pinned, .pointerRested, .pinned), (.pinned, .pointerLeft, .pinned),
        (.pinned, .clicked, .pinned), (.pinned, .clickedElsewhere, .collapsed), (.pinned, .dismissed, .collapsed),
    ])
    func reduces(mode: NotchMode, event: NotchEvent, expected: NotchMode) {
        #expect(NotchModeReducer.reduce(mode, event) == expected)
    }
}

struct SurfaceLayoutTests {
    @Test func quietIsExactlyTheNotch() {
        let layout = SurfaceLayout(surface: .notch(notch), isQuiet: true)
        #expect(layout.windowFrame(on: macBook.frame, isOpen: false) == CGRect(x: 663.5, y: 950, width: 185, height: 32))
    }

    /// The first menu bar icon stands 36 pt from the notch.
    @Test func busyLeavesTheMenuBarIconsFree() {
        let frame = SurfaceLayout(surface: .notch(notch), isQuiet: false).windowFrame(on: macBook.frame, isOpen: false)
        #expect(frame.midX == 756 && frame.maxY == 982 && frame.height == 32)
        #expect(frame.maxX - (756 + notch.width / 2) <= 36)
    }

    @Test func theCapsuleStandsBelowTheTopOfItsDisplay() {
        let layout = SurfaceLayout(surface: .capsule, isQuiet: false)
        #expect(layout.windowFrame(on: external.frame, isOpen: false) == CGRect(x: 695, y: 2394, width: 56, height: 26))
        #expect(layout.windowFrame(on: external.frame, isOpen: true).maxY == 2420)
        #expect(layout.flare(isOpen: true) == 0)
        #expect(layout.bottomRadius(isOpen: false) == 13)
        #expect(layout.rowHeight(isOpen: true) > layout.rowHeight(isOpen: false))
    }

    @Test(arguments: [true, false])
    func openIsWideEnoughWhateverTheState(isQuiet: Bool) {
        let frame = SurfaceLayout(surface: .notch(notch), isQuiet: isQuiet).windowFrame(on: macBook.frame, isOpen: true)
        #expect(frame.width == SurfaceLayout.openWidth + 20 + 88 && frame.midX == 756 && frame.maxY == 982)
    }
}

struct NotchShapeTests {
    private let rect = CGRect(x: 0, y: 0, width: 100, height: 40)

    @Test func flaresAtTheTopAndRoundsTheBottom() {
        let path = NotchShape(flare: 6, bottomRadius: 9, roundsTop: false).path(in: rect)
        #expect(path.contains(CGPoint(x: 50, y: 1)) && path.contains(CGPoint(x: 7, y: 20)))
        #expect(!path.contains(CGPoint(x: 3, y: 20)) && !path.contains(CGPoint(x: 6.5, y: 39.5)))
        #expect(path.boundingRect.width == 100)
    }

    @Test func theCapsuleRoundsAllCorners() {
        let path = NotchShape(flare: 0, bottomRadius: 14, roundsTop: true).path(in: rect)
        #expect(!path.contains(CGPoint(x: 1, y: 1)) && !path.contains(CGPoint(x: 1, y: 39)) && path.contains(CGPoint(x: 50, y: 20)))
    }
}

@MainActor @Suite(.timeLimit(.minutes(1)))
struct SurfaceControllerTests {
    /// Far from every display, so that a test run shows nothing.
    private let away = Screen(id: 9, frame: CGRect(x: -20000, y: -20000, width: 1512, height: 982), notch: notch)
    private let working = HubSignal(state: .working, count: 1, label: "")
    private final class Counter { var value = 0 }

    private func make(_ closes: Counter = Counter()) -> SurfaceController {
        let delays = SurfaceController.Delays(rest: .milliseconds(40), leave: .milliseconds(40), shrink: .milliseconds(40))
        return SurfaceController(screen: away, surface: .notch(notch), signal: working, title: "T", delays: delays,
                                 onClose: { closes.value += 1 }) { _ in Text("Content") }
    }

    @Test func aRestingPointerOpensAndLeavingCloses() async throws {
        let closes = Counter(), surface = make(closes)
        surface.pointer(isInside: true)
        #expect(surface.model.mode == .collapsed)
        try await Task.sleep(for: .milliseconds(300))
        #expect(surface.model.mode == .peeking && closes.value == 0)
        surface.pointer(isInside: false)
        try await Task.sleep(for: .milliseconds(300))
        #expect(surface.model.mode == .collapsed && closes.value == 1)
        surface.remove()
    }

    @Test func aPassingPointerOpensNothing() async throws {
        let surface = make()
        surface.pointer(isInside: true)
        surface.pointer(isInside: false)
        try await Task.sleep(for: .milliseconds(300))
        #expect(surface.model.mode == .collapsed)
        surface.remove()
    }

    @Test func comingBackKeepsItOpen() async throws {
        let surface = make()
        surface.handle(.pointerRested)
        surface.pointer(isInside: false)
        surface.pointer(isInside: true)
        try await Task.sleep(for: .milliseconds(300))
        #expect(surface.model.mode == .peeking)
        surface.remove()
    }

    @Test func onlyAClickOutsideCloses() {
        let surface = make()
        surface.clicked(at: .zero)
        #expect(surface.model.mode == .collapsed)
        surface.handle(.clicked)
        surface.model.drawnSize = CGSize(width: 440, height: 200)
        let top = CGPoint(x: away.frame.midX, y: away.frame.maxY)
        surface.clicked(at: CGPoint(x: top.x, y: top.y - 100))
        #expect(surface.model.mode == .pinned)
        surface.clicked(at: CGPoint(x: top.x, y: top.y - 300)) // in the window, below what is drawn
        #expect(surface.model.mode == .collapsed)
        surface.remove()
    }

    @Test func aRemovedSurfaceIgnoresItsTimers() async throws {
        let surface = make()
        surface.pointer(isInside: true)
        surface.remove()
        try await Task.sleep(for: .milliseconds(200))
        #expect(surface.model.mode == .collapsed)
    }

    @Test func takesANewSignalAndSurface() {
        let surface = make()
        surface.update(screen: external, surface: .capsule, signal: HubSignal(state: .waiting, count: 2, label: ""))
        #expect(surface.model.surface == .capsule && surface.model.signal.count == 2 && surface.screen == external)
        surface.remove()
    }
}
