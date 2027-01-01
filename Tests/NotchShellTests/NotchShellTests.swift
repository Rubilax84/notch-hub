import AppKit
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

private let notch = CGRect(x: 663.5, y: 950, width: 185, height: 32)
private let macBook = Screen(id: 1, frame: CGRect(x: 0, y: 0, width: 1512, height: 982), camera: .notch(notch))
private let external = Screen(id: 2, frame: CGRect(x: -557, y: 982, width: 2560, height: 1440))
private let capsule = Surface.capsule(below: CGPoint(x: 723, y: 2422))
/// The same Mac with an island: its menu bar is 45 high.
private let underIsland = CGPoint(x: 756, y: 937)
private let islandMac = Screen(id: 1, frame: macBook.frame, camera: .island(below: underIsland))

private let attention = Attention(id: UUID(), title: "Look", announcement: "Someone asks")
private let quiet = HubSignal.quiet
private let asking = HubSignal.busy(.waiting, "1", attention: attention)
private let onMacBook = CGPoint(x: 700, y: 500), onExternal = CGPoint(x: 0, y: 1500)

private func place(_ screens: [Screen], _ signal: HubSignal, pointer: CGPoint = onMacBook, current: Screen.ID? = nil) -> Placement {
    PlacementPolicy.place(on: screens, signal: signal, pointer: pointer, current: current)
}

struct PlacementPolicyTests {
    private let covered = Screen(id: 2, frame: external.frame, isCovered: true)
    private let third = Screen(id: 3, frame: CGRect(x: 4000, y: 0, width: 1000, height: 800))

    @Test func aQuietHubIsOnlyInTheNotch() {
        #expect(place([macBook, external], quiet) == Placement(surfaces: [1: .notch(notch)]))
        #expect(place([external], quiet) == Placement())
    }

    @Test(arguments: Glance.Urgency.allCases)
    func aBusyHubIsOnEveryDisplay(urgency: Glance.Urgency) {
        let signal = HubSignal.busy(urgency)
        #expect(place([macBook, external], signal) == Placement(surfaces: [1: .notch(notch), 2: capsule]))
    }

    @Test(arguments: Glance.Urgency.allCases)
    func aCapsuleMayWaitUntilTheUserIsNeeded(urgency: Glance.Urgency) {
        func shown(_ signal: HubSignal) -> [Screen.ID: Surface] {
            PlacementPolicy.place(on: [macBook, external], signal: signal, capsule: .whenNeeded, pointer: onMacBook, current: nil).surfaces
        }
        #expect(shown(.busy(urgency)).keys.contains(2) == (urgency == .waiting))
        #expect(shown(.busy(urgency)).keys.contains(1)) // the notch is always there
        #expect(!shown(quiet).keys.contains(2) && shown(.busy(.news, attention: attention)).keys.contains(2))
    }

    @Test func aCapsuleMayAlwaysBeThere() {
        let shown = PlacementPolicy.place(on: [macBook, external], signal: quiet, capsule: .always, pointer: onMacBook, current: nil)
        #expect(shown == Placement(surfaces: [1: .notch(notch), 2: capsule]))
        #expect(PlacementPolicy.place(on: [covered], signal: asking, capsule: .always, pointer: .zero, current: nil).surfaces.isEmpty, "but not over a full screen app")
    }

    @Test func thereIsRoomInANotchAndWhereNoAppHasTheWholeDisplay() {
        let coveredNotch = Screen(id: 1, frame: macBook.frame, camera: .notch(notch), isCovered: true)
        for capsule in CapsuleRule.allCases {
            func hasRoom(_ screens: [Screen]) -> Bool { PlacementPolicy.hasRoom(on: screens, capsule: capsule) }
            #expect(hasRoom([covered, coveredNotch]) && !hasRoom([covered]) && !hasRoom([]))
            #expect(hasRoom([external]) == (capsule != .never), "agents must not wait for an answer where nobody is asked")
        }
    }

    @Test(arguments: [quiet, .busy(.ongoing), .busy(.waiting), asking]) func theHubMayStayInTheNotch(signal: HubSignal) {
        func shown(_ screens: [Screen], current: Screen.ID? = nil) -> Placement {
            PlacementPolicy.place(on: screens, signal: signal, capsule: .never, pointer: CGPoint(x: external.frame.midX, y: external.frame.midY), current: current)
        }
        let isAsking = signal.attention != nil
        #expect(shown([macBook, external]) == Placement(surfaces: [1: .notch(notch)], attention: isAsking ? 1 : nil), "a request opens there, wherever the pointer is")
        #expect(shown([macBook, external], current: 2) == shown([macBook, external]), "it leaves the display where it was open")
        #expect(shown([external]) == Placement())
    }

    @Test func attentionOpensTheDisplayWithThePointer() {
        #expect(place([macBook, external], asking) == Placement(surfaces: [1: .notch(notch), 2: capsule], attention: 1))
        #expect(place([macBook, external], asking, pointer: onExternal).attention == 2)
        #expect(place([macBook, external], asking, pointer: CGPoint(x: 700, y: 982)).attention == 1) // at the very top of the lower one
        #expect(place([macBook, external], asking, pointer: CGPoint(x: 0, y: 2422)).attention == 2) // and of the upper one
        #expect(place([macBook, external], asking, pointer: CGPoint(x: -557, y: 1500)).attention == 2) // at the left edge
        #expect(place([external, third], asking, pointer: CGPoint(x: -900, y: -900)).attention == 2) // nowhere
        #expect(place([external, macBook], asking, pointer: CGPoint(x: -900, y: -900)).attention == 1)
    }

    /// Also when the state itself says nothing.
    @Test func attentionShowsTheHubEverywhere() {
        #expect(place([macBook, external], HubSignal(title: "Quiet", attention: attention)).surfaces.count == 2)
    }

    @Test func attentionStaysWhereItIs() {
        #expect(place([macBook, external], asking, pointer: onExternal, current: 1).attention == 1)
        #expect(place([macBook, external], asking, pointer: onMacBook, current: 2).attention == 2)
    }

    @Test func attentionMovesWhenItsDisplayGoesAway() {
        #expect(place([macBook], asking, pointer: onExternal, current: 2).attention == 1)
        #expect(place([external, third], asking, pointer: CGPoint(x: 4100, y: 10), current: 1).attention == 3)
    }

    @Test func attentionKeepsOffAFullScreenApp() {
        #expect(place([macBook, covered], asking, pointer: onExternal) == Placement(surfaces: [1: .notch(notch)], attention: 1))
        #expect(place([macBook, covered], asking, pointer: onExternal, current: 2).attention == 1)
        #expect(place([covered, third], asking, pointer: onExternal).attention == 3)
        #expect(place([covered], asking, pointer: onExternal) == Placement()) // nowhere to go: the asker decides without us
        let inner = Screen(id: 1, frame: macBook.frame, camera: .notch(notch), isCovered: true)
        #expect(place([inner, external], asking).attention == 1) // the strip beside the camera is free even then
    }

    @Test func anIslandShowsTheHubByTheRulesOfTheCapsule() {
        #expect(place([islandMac], quiet) == Placement())
        #expect(place([islandMac, external], HubSignal.busy(.ongoing, "1")).surfaces == [1: .capsule(below: underIsland), 2: capsule])
        #expect(place([external, islandMac], asking, pointer: CGPoint(x: -900, y: -900)).attention == 1) // the built-in one, as with a notch
        let taken = Screen(id: 1, frame: macBook.frame, camera: .island(below: underIsland), isCovered: true)
        #expect(place([taken, external], asking) == Placement(surfaces: [2: capsule], attention: 2)) // no black strip to stand in
    }
}

struct CoveredDisplaysTests {
    private let display = CGRect(x: -557, y: -1440, width: 2560, height: 1440)

    @Test func aFullScreenAppHidesTheCapsuleButNotTheNotch() {
        var (inner, outer) = (macBook, external)
        inner.isCovered = true
        outer.isCovered = true
        #expect(place([inner, outer], HubSignal.busy(.waiting, "1")).surfaces == [1: .notch(notch)])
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

    @Test(arguments: [NotchMode.collapsed, .peeking, .pinned])
    func attentionOpensOverWhatWasThereAndGivesItBack(mode: NotchMode) {
        let called = NotchModeReducer.reduce(mode, .called)
        #expect(called.isOpen && called.page == .attention)
        #expect(NotchModeReducer.reduce(called, .called) == called)
        #expect(NotchModeReducer.reduce(called, .released) == mode)
        #expect(NotchModeReducer.reduce(mode, .released) == mode)
        #expect(mode.page == .overview)
    }

    /// Nothing the pointer does closes it. What is underneath may close meanwhile, but not open.
    @Test(arguments: [
        (NotchMode.collapsed, NotchEvent.pointerRested, NotchMode.collapsed), (.collapsed, .pointerLeft, .collapsed), (.collapsed, .clicked, .collapsed),
        (.collapsed, .clickedElsewhere, .collapsed), (.collapsed, .dismissed, .collapsed),
        (.peeking, .pointerRested, .peeking), (.peeking, .pointerLeft, .collapsed), (.peeking, .clicked, .peeking), (.peeking, .clickedElsewhere, .collapsed),
        (.pinned, .pointerRested, .pinned), (.pinned, .pointerLeft, .pinned), (.pinned, .clicked, .pinned),
        (.pinned, .clickedElsewhere, .collapsed), (.pinned, .dismissed, .collapsed),
    ])
    func attentionIsNotClosedByThePointer(under: NotchMode, event: NotchEvent, left: NotchMode) {
        let called = NotchModeReducer.reduce(under, .called)
        let after = NotchModeReducer.reduce(called, event)
        #expect(after.isOpen && after.page == .attention)
        #expect(NotchModeReducer.reduce(after, .released) == left)
    }
}

struct SurfaceLayoutTests {
    @Test func quietIsExactlyTheNotch() {
        let layout = SurfaceLayout(surface: .notch(notch), compact: .nothing)
        #expect(layout.compactWidth == 185 && layout.rowHeight(isOpen: false) == 32 && layout.top == CGPoint(x: 756, y: 982))
        #expect(layout.windowFrame(isOpen: false) == CGRect(x: 663, y: 950, width: 186, height: 32))
    }

    /// The first menu bar icon stands 36 pt from the notch.
    @Test func busyLeavesTheMenuBarIconsFree() {
        let layout = SurfaceLayout(surface: .notch(notch), compact: .glance), frame = layout.windowFrame(isOpen: false)
        #expect(frame.midX == 756 && frame.maxY == 982 && frame.height == 32)
        #expect((layout.compactWidth - 185) / 2 + layout.flare(isOpen: false) <= 36)
    }

    @Test func theCapsuleStandsBelowTheTopOfItsDisplay() {
        let layout = SurfaceLayout(surface: capsule, compact: .glance)
        #expect(layout.windowFrame(isOpen: false) == CGRect(x: 703, y: 2394, width: 40, height: 26))
        #expect(layout.windowFrame(isOpen: true).maxY == 2420)
        #expect(layout.flare(isOpen: true) == 0)
        #expect(layout.bottomRadius(isOpen: false) == 13)
        #expect(layout.rowHeight(isOpen: true) > layout.rowHeight(isOpen: false))
    }

    @Test func theCapsuleIsAsWideAsItsWordsAndTheNotchIsNot() {
        func layout(_ words: String?, _ surface: Surface = capsule, attention: Attention? = nil) -> SurfaceLayout {
            let glance = Glance(urgency: .warning, symbol: "gauge", color: .red, text: "100", words: words, label: "Near")
            return SurfaceLayout(surface: surface, signal: HubSignal(title: "Hub", glance: glance, attention: attention))
        }
        let short = layout("2 to fix"), long = layout("Claude work 100%"), number = layout(nil)
        #expect(number.wordsWidth > 20 && short.wordsWidth > number.wordsWidth && long.wordsWidth > short.wordsWidth, "without words the number stands there")
        #expect(long.compactWidth == 11 + 18 + 6 + long.wordsWidth + 11, "with the same room at both ends")
        #expect(layout(String(repeating: "long ", count: 40)).wordsWidth == 200)
        #expect(layout("Claude work 100%", .notch(notch)).wordsWidth == 0)
        #expect(layout("Claude work 100%", .notch(notch)).compactWidth == SurfaceLayout(surface: .notch(notch), compact: .glance).compactWidth)
        #expect(layout("Claude work 100%", attention: Attention(id: UUID(), title: "A", announcement: "A")).wordsWidth == 0, "a dot has none")
    }

    @Test func openIsAsTallAsTheDisplayLetsIt() {
        #expect(SurfaceLayout(surface: .notch(notch), compact: .nothing, floor: 0).openHeightLimit == 900)
        let low = SurfaceLayout(surface: .notch(notch), compact: .nothing, floor: 382) // 600 high
        #expect(low.openHeightLimit == 540 && low.windowFrame(isOpen: true).minY == 390)
    }

    @Test(arguments: [SurfaceLayout.Compact.nothing, .dot, .glance])
    func openIsWideEnoughWhateverTheState(compact: SurfaceLayout.Compact) {
        let frame = SurfaceLayout(surface: .notch(notch), compact: compact).windowFrame(isOpen: true)
        #expect(frame.width == SurfaceLayout.openWidth + 20 + 88 && frame.midX == 756 && frame.maxY == 982)
    }

    @Test func cornersAreAShareOfTheHeight() {
        func layout(_ height: CGFloat) -> SurfaceLayout {
            SurfaceLayout(surface: .notch(CGRect(x: 0, y: 0, width: 185, height: height)), compact: .glance)
        }
        #expect(layout(32).bottomRadius(isOpen: false) == 9 && layout(32).flare(isOpen: false) == 6)
        #expect(layout(16).bottomRadius(isOpen: false) == 4.5 && layout(16).flare(isOpen: false) == 3)
        #expect(layout(16).bottomRadius(isOpen: true) == 16 && layout(16).flare(isOpen: true) == 10) // the open surface keeps its own
    }

    @Test func theOpenRowHasRoomForItsButtonBesideALowNotch() {
        func row(_ height: CGFloat, isOpen: Bool) -> CGFloat {
            SurfaceLayout(surface: .notch(CGRect(x: 0, y: 0, width: 111, height: height)), compact: .glance).rowHeight(isOpen: isOpen)
        }
        #expect(row(20, isOpen: true) == 28 && row(20, isOpen: false) == 20)
        #expect(row(33.5, isOpen: true) == 33.5 && row(33.5, isOpen: false) == 33.5)
    }
}

struct CompactTests {
    @Test func attentionElsewhereIsADot() {
        let rest = SurfaceLayout(surface: capsule, signal: quiet)
        #expect(rest.compact == .nothing && rest.compactWidth == 56 && rest.windowFrame(isOpen: false).width == 56, "it can be seen and clicked")
        #expect(SurfaceLayout(surface: capsule, signal: HubSignal.busy(.ongoing, "1")).compact == .glance)
        #expect(SurfaceLayout(surface: capsule, signal: asking).compact == .dot)
    }

    @Test func theDotTakesNoMoreRoomThanANumber() {
        let circle = SurfaceLayout(surface: capsule, compact: .dot).windowFrame(isOpen: false)
        #expect(circle.width == circle.height)
        #expect(SurfaceLayout(surface: .notch(notch), compact: .dot).compactWidth == SurfaceLayout(surface: .notch(notch), compact: .glance).compactWidth)
        #expect(SurfaceLayout(surface: .notch(notch), compact: .dot).flare(isOpen: false) == 6)
        #expect(SurfaceLayout(surface: .notch(notch), compact: .nothing).flare(isOpen: false) == 0)
    }
}

struct StripLayoutTests {
    @Test(arguments: [(false, false, 0), (true, false, 20), (false, true, 27), (true, true, 27)] as [(Bool, Bool, CGFloat)])
    func theClosedNotchReachesDownForWhatItSays(hasNote: Bool, hasLine: Bool, height: CGFloat) {
        let hole = CGRect(x: 663, y: 950, width: 185, height: 32)
        func layout(_ surface: Surface, attention: Attention? = nil) -> SurfaceLayout {
            let glance = Glance(urgency: .ongoing, symbol: "x", color: .red, text: "1", words: "1", label: "x", note: hasNote ? .init(id: "a", title: "a", state: "Done", color: .red) : nil, progress: hasLine ? .init(0.4, .red, id: "b", title: "b") : nil)
            return SurfaceLayout(surface: surface, signal: HubSignal(title: "Hub", glance: glance, attention: attention))
        }
        let notch = layout(.notch(hole)), frame = notch.windowFrame(isOpen: false)
        #expect(notch.stripHeight == height && frame.maxY == 982 && frame.height == 32 + height)
        #expect(notch.windowFrame(isOpen: true).height == SurfaceLayout(surface: .notch(hole), compact: .glance).windowFrame(isOpen: true).height)
        #expect(layout(.notch(hole), attention: Attention(id: UUID(), title: "a", announcement: "a")).stripHeight == 0)
        #expect(layout(.capsule(below: CGPoint(x: 100, y: 900))).stripHeight == 0, "a capsule has its words in itself")
    }

    /// The camera's housing hides what lies under it, on a real display only: a line at its lower edge was seen at the two ends alone.
    @Test(arguments: [(.waiting, 4), (.failure, 4), (.warning, 0), (.news, 0)] as [(Happening.Weight, CGFloat)])
    func theStillEdgeLiesBelowTheHousing(weight: Happening.Weight, height: CGFloat) {
        let hole = Surface.notch(CGRect(x: 663, y: 950, width: 185, height: 32)), happenings = [Happening("a", weight, .red)]
        func layout(_ surface: Surface, _ note: Glance.Note? = nil, attention: Attention? = nil) -> SurfaceLayout {
            SurfaceLayout(surface: surface, signal: HubSignal(title: "Hub", glance: Glance(urgency: .news, symbol: "x", color: .red, label: "x", note: note), happenings: happenings, attention: attention))
        }
        #expect(layout(hole).stripHeight == height && layout(hole).windowFrame(isOpen: false).height == 32 + height)
        #expect(layout(hole, attention: Attention(id: UUID(), title: "a", announcement: "a")).stripHeight == height)
        #expect(layout(hole, .init(id: "a", title: "a", state: "Failed", color: .red)).stripHeight == 20, "the words are below it already")
        #expect(layout(.capsule(below: CGPoint(x: 100, y: 900))).stripHeight == 0, "nothing hides the edge of a capsule")
        #expect(SurfaceLayout(surface: hole, signal: HubSignal(title: "Hub", glow: .yellow)).stripHeight == 4, "a glow has an edge too")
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

    /// The corner a window of the system would have.
    @Test func theOpenCornerIsTheSystemsOwn() {
        let rect = CGRect(x: 0, y: 0, width: 480, height: 400), body = rect.insetBy(dx: 10, dy: 0)
        let path = NotchShape(flare: 10, bottomRadius: 34, roundsTop: false).path(in: rect)
        let system = Path(roundedRect: body, cornerRadii: RectangleCornerRadii(bottomLeading: 34, bottomTrailing: 34), style: .continuous)
        for y in stride(from: 340.5, to: 400, by: 1) {
            for x in stride(from: 10.5, to: 60, by: 1) {
                #expect(path.contains(CGPoint(x: x, y: y)) == system.contains(CGPoint(x: x, y: y)))
                #expect(path.contains(CGPoint(x: 480 - x, y: y)) == path.contains(CGPoint(x: x, y: y)))
            }
        }
    }

    /// The glass has to end where the surface ends, everywhere but in the flares.
    @Test(arguments: [false, true]) func itsBodyIsTheSameWithoutFlares(roundsTop: Bool) {
        let shape = NotchShape(flare: roundsTop ? 0 : 10, bottomRadius: 16, roundsTop: roundsTop)
        let rect = CGRect(x: 0, y: 0, width: 480, height: 200), whole = shape.path(in: rect), body = shape.body.path(in: rect.insetBy(dx: shape.flare, dy: 0))
        for y in stride(from: 0.5, to: 200, by: 1) {
            for x in stride(from: shape.flare + 0.5, to: 60, by: 1) where roundsTop || y > shape.flare {
                #expect(whole.contains(CGPoint(x: x, y: y)) == body.contains(CGPoint(x: x, y: y)))
            }
        }
        #expect(body.boundingRect == rect.insetBy(dx: shape.flare, dy: 0))
    }

    /// Lower than its corners while it closes.
    @Test func aLowOneStaysInItsPlace() {
        let low = CGRect(x: 0, y: 0, width: 100, height: 12)
        #expect(low.insetBy(dx: -0.01, dy: -0.01).contains(NotchShape(flare: 6, bottomRadius: 34, roundsTop: false).path(in: low).boundingRect))
    }

    @Test func theCapsuleRoundsAllCorners() {
        let path = NotchShape(flare: 0, bottomRadius: 14, roundsTop: true).path(in: rect)
        #expect(!path.contains(CGPoint(x: 1, y: 1)) && !path.contains(CGPoint(x: 1, y: 39)) && path.contains(CGPoint(x: 50, y: 20)))
    }
}

@MainActor @Suite(.timeLimit(.minutes(1)))
struct SurfaceControllerTests {
    /// Far from every display, so that a test run shows nothing.
    private let away = Report.notches[0].screen
    private let hole = Surface.notch(Report.notches[0].hole)
    private let working = HubSignal.busy(.ongoing, "1")
    private final class Counter { var value = 0 }

    private func make(_ closes: Counter = Counter()) -> SurfaceController {
        let delays = SurfaceController.Delays(pointer: .init(rest: .milliseconds(40), restOnWords: .milliseconds(40), leave: .milliseconds(40)), shrink: .milliseconds(40))
        return SurfaceController(screen: away, surface: hole, signal: working, delays: delays,
                                 onChange: { if $1.overview == .closed, $0.overview != .closed { closes.value += 1 } }) { _, _ in Text("Content") }
    }

    @Test func aRestingPointerOpensAndLeavingCloses() async throws {
        let closes = Counter(), surface = make(closes)
        surface.pointer(isInside: true)
        #expect(surface.model.mode == .collapsed)
        #expect(await eventually { surface.model.mode == .peeking } && closes.value == 0)
        surface.pointer(isInside: false)
        #expect(await eventually { surface.model.mode == .collapsed } && closes.value == 1)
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

    /// A page that was asked for must not go away with the pointer.
    @Test func aClickInsideKeepsWhatThePointerHasOpened() {
        let surface = make()
        surface.handle(.pointerRested)
        surface.model.drawnSize = CGSize(width: 440, height: 200)
        surface.clicked(at: CGPoint(x: away.frame.midX, y: away.frame.maxY - 100))
        #expect(surface.model.mode == .pinned)
        surface.handle(.dismissed)
        surface.handle(.called)
        surface.clicked(at: CGPoint(x: away.frame.midX, y: away.frame.maxY - 100))
        #expect(surface.model.mode == NotchMode(overview: .closed, isAttending: true), "what wants attention is not the overview")
        surface.remove()
    }

    @Test func aVisitLastsFromTheOpeningToTheClosingAlsoUnderAttention() {
        let surface = make(), before = surface.model.visit
        surface.handle(.pointerRested)
        let first = surface.model.visit
        #expect(first != before && first.display == away.id)
        surface.handle(.clicked)
        surface.handle(.called)
        surface.handle(.released)
        #expect(surface.model.visit == first)
        surface.handle(.dismissed)
        #expect(surface.model.visit == first, "what it was is still seen while it closes")
        surface.handle(.called)
        surface.handle(.released)
        #expect(surface.model.visit == first, "nobody has opened the overview")
        surface.handle(.clicked)
        #expect(surface.model.visit != first)
        surface.remove()
    }

    @Test func aRemovedSurfaceIgnoresItsTimers() async throws {
        let surface = make()
        surface.pointer(isInside: true)
        surface.remove()
        try await Task.sleep(for: .milliseconds(200))
        #expect(surface.model.mode == .collapsed)
    }

    @Test func aRemovedSurfaceLeavesNoWindowBehind() async throws {
        let surface = make(), panel = try #require(surface.panel)
        surface.remove()
        #expect(surface.panel == nil && panel.ignoresMouseEvents)
        #expect(await eventually { !panel.isVisible }, "also while the displays sleep")
    }

    /// The window is never the one with the keyboard, and buttons would look switched off for it.
    @Test func buttonsLookAlive() async throws {
        struct Probe: View {
            @Environment(\.appearsActive) private var isActive
            let tell: (Bool) -> Void
            var body: some View { Color.clear.onAppear { tell(isActive) } }
        }
        var seen: [Bool] = []
        let surface = SurfaceController(screen: away, surface: hole, signal: working, onChange: { _, _ in }) { _, _ in Probe { seen.append($0) } }
        surface.handle(.clicked)
        try await Task.sleep(for: .milliseconds(200))
        #expect(seen == [true] && surface.panel?.isKeyWindow == false)
        surface.remove()
    }

    @Test func takesANewSignalAndSurface() {
        let surface = make()
        surface.update(screen: external, surface: capsule, signal: HubSignal.busy(.waiting, "2"))
        #expect(surface.model.surface == capsule && surface.model.signal.glance?.text == "2" && surface.model.place == DisplayPlace(external))
        surface.remove()
    }

    /// The menu bar can change its height while the display stays as it is.
    @Test func followsItsPointAtOnce() {
        let surface = make(), point = CGPoint(x: away.frame.midX, y: away.frame.maxY - 45)
        surface.update(screen: away, surface: .capsule(below: point), signal: working)
        #expect(surface.panel?.frame.maxY == point.y - 2)
        surface.update(screen: away, surface: .capsule(below: CGPoint(x: point.x, y: point.y + 5)), signal: working)
        #expect(surface.panel?.frame.maxY == point.y + 3)
        surface.remove()
    }
}

/// The whole shell on displays that are not there, so that a test run shows nothing.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct NotchShellTests {
    private final class World {
        var screens: [Screen]
        var pointer: CGPoint
        var spoken: [String] = []
        var opens = 0, closes = 0
        var reducesMotion = false
        init(_ screens: [Screen], pointer: CGPoint) { (self.screens, self.pointer) = (screens, pointer) }
    }

    private let inner = Screen(id: 1, frame: Report.notches[0].frame, camera: Report.notches[0].camera)
    private let outer = Screen(id: 2, frame: CGRect(x: -20557, y: -19018, width: 2560, height: 1440))
    private let onInner = CGPoint(x: -19500, y: -19500), onOuter = CGPoint(x: -20000, y: -18500)

    private func shell(_ world: World, _ signal: HubSignal = quiet) -> NotchShell<Text> {
        let surroundings = Surroundings(screens: { world.screens }, pointer: { world.pointer }, reducesMotion: { world.reducesMotion }, announce: { world.spoken.append($0) })
        let shell = NotchShell(signal: signal, surroundings: surroundings, onOpen: { world.opens += 1 }, onClose: { world.closes += 1 }) { page, _ in Text(page == .attention ? "attention" : "overview") }
        shell.arrange()
        return shell
    }

    private func modes(_ shell: NotchShell<Text>) -> [Screen.ID: NotchMode] { shell.surfaces.mapValues(\.model.mode) }
    private func end(_ shell: NotchShell<Text>) { shell.surfaces.values.forEach { $0.remove() } }
    private let called = NotchMode(overview: .closed, isAttending: true)

    @Test func opensByItselfOnOneDisplayAndClosesAgain() {
        let world = World([inner, outer], pointer: onOuter), shell = shell(world)
        defer { end(shell) }
        #expect(modes(shell) == [1: .collapsed])
        shell.show(asking)
        #expect(modes(shell) == [1: .collapsed, 2: called])
        #expect(shell.surfaces[1]?.model.layout.compact == .dot)
        world.pointer = onInner // it does not follow
        shell.arrange()
        #expect(modes(shell) == [1: .collapsed, 2: called])
        shell.show(quiet)
        #expect(modes(shell) == [1: .collapsed])
        #expect(world.closes == 0 && world.opens == 0) // nobody has looked at the overview
    }

    @Test func tellsWhenThereIsRoomForItAndWhenThereIsNoMore() {
        let world = World([], pointer: onOuter), surroundings = Surroundings(screens: { world.screens }, pointer: { world.pointer }, announce: { _ in })
        var told: [Bool] = []
        let shell = NotchShell(signal: quiet, surroundings: surroundings, onRoom: { told.append($0) }, onClose: {}) { _, _ in Text("page") }
        defer { end(shell) }
        shell.arrange()
        #expect(told.isEmpty) // none is what everybody goes by until told
        world.screens = [outer]
        shell.arrange()
        shell.arrange()
        #expect(told == [true])
        world.screens[0].isCovered = true
        shell.arrange()
        #expect(told == [true, false])
    }

    @Test func aNewRuleForCapsulesHoldsAtOnce() {
        let world = World([outer], pointer: onOuter), shell = shell(world, .busy(.ongoing))
        defer { end(shell) }
        #expect(modes(shell) == [2: .collapsed])
        shell.capsule = .whenNeeded
        #expect(modes(shell).isEmpty)
        shell.capsule = .whenBusy
        #expect(modes(shell) == [2: .collapsed])
    }

    /// With the lid closed nobody could answer: the agents are to ask in their own windows from then on.
    @Test func withoutCapsulesThereIsNoRoomOnOtherDisplays() {
        let world = World([outer], pointer: onOuter), surroundings = Surroundings(screens: { world.screens }, pointer: { world.pointer }, announce: { _ in })
        var told: [Bool] = []
        let shell = NotchShell(signal: asking, surroundings: surroundings, onRoom: { told.append($0) }, onClose: {}) { _, _ in Text("page") }
        defer { end(shell) }
        shell.arrange()
        #expect(told == [true] && modes(shell).count == 1)
        shell.capsule = .never
        #expect(told == [true, false] && modes(shell).isEmpty)
        world.screens = [inner, outer]
        shell.arrange()
        #expect(told == [true, false, true] && Array(modes(shell).keys) == [1])
    }

    /// Nobody sees it then, and what moves in it would take a whole core. A request is another matter.
    @Test func leavesOutTheOverviewWhileTheDisplaysSleep() async throws {
        let world = World([inner], pointer: onInner), shell = shell(world), workspace = NSWorkspace.shared.notificationCenter
        defer { end(shell) }
        shell.start()
        let surface = try #require(shell.surfaces[1]), panel = try #require(surface.panel)
        func shows(_ text: String) -> Bool { AccessibleTree(panel).words.contains(text) }
        surface.handle(.clicked)
        #expect(await eventually { shows("overview") })
        let visit = surface.model.visit

        workspace.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
        #expect(await eventually { !shows("overview") })
        #expect(surface.model.mode == .pinned && world.closes == 0, "it is not closed, and what it tells is not seen")
        shell.show(asking)
        #expect(await eventually { shows("attention") })
        shell.show(quiet)
        #expect(await eventually { !shows("attention") && !shows("overview") })

        workspace.post(name: NSWorkspace.screensDidWakeNotification, object: nil)
        #expect(await eventually { shows("overview") })
        #expect(surface.model.visit == visit)
    }

    /// The notice of the waking may not come. An open hub must never be empty before the eyes of the user.
    @Test(arguments: [NotchEvent.clicked, .pointerRested]) func isAwakeWhenSomebodyOpensIt(event: NotchEvent) throws {
        let shell = shell(World([inner], pointer: onInner))
        defer { end(shell) }
        let model = try #require(shell.surfaces[1]).model
        shell.displaysChanged(areAwake: false)
        shell.surfaces[1]?.handle(.pointerLeft)
        #expect(!model.isAwake)
        shell.surfaces[1]?.handle(event)
        #expect(model.isAwake && model.mode.isOpen)
    }

    @Test func theNextAttentionGoesWhereThePointerIsThen() {
        let world = World([inner, outer], pointer: onOuter), shell = shell(world)
        defer { end(shell) }
        shell.show(asking)
        world.pointer = onInner
        var other = asking
        other.attention?.id = UUID()
        shell.show(other) // the next in the queue stays
        #expect(modes(shell)[2] == called)
        shell.show(quiet)
        shell.show(asking)
        #expect(modes(shell) == [1: called, 2: .collapsed])
        shell.show(quiet)
        #expect(modes(shell) == [1: .collapsed] && world.closes == 0) // closed, and the overview was not seen
    }

    @Test func movesWhenItsDisplayGoesAwayOrIsCovered() {
        let world = World([inner, outer], pointer: onOuter), shell = shell(world)
        defer { end(shell) }
        shell.show(asking)
        world.screens = [inner]
        shell.arrange()
        #expect(modes(shell) == [1: called])
        world.screens = [inner, outer]
        shell.arrange() // and does not go back
        #expect(modes(shell) == [1: called, 2: .collapsed])
        world.screens = [outer] // the lid is closed
        shell.arrange()
        #expect(modes(shell) == [2: called])
        world.screens = [inner, Screen(id: 2, frame: outer.frame, isCovered: true)]
        shell.arrange()
        #expect(modes(shell) == [1: called])
    }

    @Test func givesTheOverviewBack() {
        let world = World([inner, outer], pointer: onInner), shell = shell(world, HubSignal.busy(.ongoing, "1"))
        defer { end(shell) }
        shell.surfaces[1]?.handle(.clicked)
        shell.show(asking)
        #expect(shell.surfaces[1]?.model.mode.page == .attention)
        shell.show(quiet)
        #expect(modes(shell)[1] == .pinned && world.opens == 1 && world.closes == 0)
        shell.surfaces[1]?.handle(.dismissed)
        #expect(modes(shell)[1] == .collapsed && world.opens == 1 && world.closes == 1)
    }

    @Test func anOpenOverviewStaysOnItsDisplayWhenAttentionLeavesIt() {
        let world = World([inner, outer], pointer: onOuter), shell = shell(world, HubSignal.busy(.ongoing, "1"))
        defer { end(shell) }
        shell.surfaces[2]?.handle(.clicked)
        shell.show(asking)
        #expect(shell.surfaces[2]?.model.mode.page == .attention)
        world.screens[1].isCovered = true
        shell.arrange()
        #expect(modes(shell) == [1: called, 2: .pinned]) // exactly one display has the buttons
        shell.surfaces[2]?.handle(.dismissed)
        #expect(modes(shell) == [1: called])
    }

    private func telling(_ happenings: Happening..., text: String = "1") -> HubSignal {
        var signal = HubSignal.busy(.waiting, text)
        signal.happenings = happenings
        return signal
    }

    private func lit(_ shell: NotchShell<Text>) -> Set<Screen.ID> { Set(shell.surfaces.filter { $0.value.light.isBreathing }.keys) }
    private func glowing(_ shell: NotchShell<Text>) -> Set<Screen.ID> { Set(shell.surfaces.filter { $0.value.light.panel != nil && !$0.value.light.isBreathing }.keys) }

    @Test func oneLightForEachEventOnEveryDisplay() {
        let world = World([inner, outer], pointer: onInner), shell = shell(world), waits = Happening("w", .waiting, .orange), done = Happening("d", .news, .green)
        defer { end(shell) }
        shell.show(telling(waits))
        #expect(lit(shell) == [1, 2])
        shell.surfaces.values.forEach { $0.light.end() }
        world.screens = [outer]
        shell.arrange()
        world.screens = [inner, outer]
        shell.arrange()
        shell.show(telling(waits, text: "2"))
        shell.displaysChanged(areAwake: false)
        shell.displaysChanged(areAwake: true)
        #expect(lit(shell) == [] && glowing(shell) == [1, 2] && shell.surfaces.count == 2, "the same thing told again, another display, a wake")
        shell.show(telling(waits, done))
        #expect(lit(shell) == [1, 2])
    }

    @Test func noLightWhileTheHubIsOpenNorAfterwards() {
        let world = World([inner, outer], pointer: onInner), shell = shell(world), waits = Happening("w", .waiting, .orange), done = Happening("d", .news, .green)
        defer { end(shell) }
        shell.show(telling(waits))
        shell.surfaces[1]?.handle(.clicked)
        #expect(lit(shell) == [], "on no display once it is open on one")
        shell.show(telling(waits, done))
        #expect(glowing(shell) == [], "nor a glow")
        shell.surfaces[1]?.handle(.dismissed)
        #expect(lit(shell) == [] && shell.surfaces[1]?.model.edge == .orange && glowing(shell) == [1, 2], "what lasts glows again")
        var asking = telling(waits, Happening("w2", .waiting, .orange))
        asking.attention = attention
        shell.show(asking)
        #expect(lit(shell) == [] && glowing(shell) == [], "it opens by itself")
        shell.show(telling(waits, Happening("w2", .waiting, .orange)))
        #expect(lit(shell) == [])
    }

    @Test func whoWantsNoLightHasNoneOfIt() {
        let world = World([inner, outer], pointer: onInner), shell = shell(world), waits = Happening("w", .waiting, .orange), done = Happening("d", .news, .green)
        defer { end(shell) }
        func edges() -> [Color?] { shell.surfaces.values.map(\.model.edge) }
        shell.lightsUp = false
        shell.show(telling(waits))
        #expect(lit(shell) == [] && glowing(shell) == [] && edges() == [nil, nil] && shell.surfaces.values.allSatisfy { $0.model.signal.telling == telling(waits).telling })
        shell.lightsUp = true
        #expect(lit(shell) == [] && glowing(shell) == [1, 2] && edges() == [.orange, .orange], "what lasts glows, what was missed does not breathe")
        shell.show(telling(waits, done))
        #expect(lit(shell) == [1, 2])
        shell.lightsUp = false
        #expect(lit(shell) == [] && glowing(shell) == [] && edges() == [nil, nil], "at once")
        world.reducesMotion = true
        shell.show(telling(waits, Happening("d2", .news, .green)))
        #expect(edges() == [nil, nil], "nor the edge in place of a breath")
    }

    private final class Audience: HubAudience {
        var news: [HubNews] = [], opens = 0, clicks = 0
        func hear(_ news: HubNews) { self.news.append(news) }
        func opened() { opens += 1 }
        func clicked() { clicks += 1 }
    }

    @Test(arguments: [true, false]) func whoeverListensHearsAllThatIsNew(lightsUp: Bool) {
        let world = World([inner, outer], pointer: onInner), shell = shell(world), audience = Audience(), waits = Happening("w", .waiting, .orange), done = Happening("d", .news, .green)
        defer { end(shell) }
        shell.lightsUp = lightsUp
        shell.show(telling(done))
        shell.join(audience)
        #expect(audience.news.map(\.isSeen) == [true] && audience.news[0].new == [] && audience.news[0].signal.happenings == [done], "nothing of what is there already is new")
        var signal = telling(done, waits)
        signal.attention = attention
        shell.show(signal)
        #expect(audience.news.count == 2 && audience.news[1].new == [waits] && !audience.news[1].isSeen && audience.news[1].signal == signal, "a card that has opened by itself is no look")
        shell.show(signal)
        #expect(audience.news.count == 2)
        shell.show(telling(done, waits))
        #expect(audience.news[2].new == [] && audience.opens == 0)
    }

    @Test func whoeverListensHearsThatTheUserLooks() {
        let world = World([inner, outer], pointer: onInner), shell = shell(world), audience = Audience()
        defer { end(shell) }
        shell.join(audience)
        #expect(!shell.isLookedAt)
        shell.surfaces[1]?.handle(.pointerRested)
        #expect(audience.opens == 1 && shell.isLookedAt)
        shell.surfaces[1]?.handle(.clicked)
        shell.show(telling(Happening("w", .waiting, .orange)))
        #expect(audience.opens == 1 && audience.news.last?.isSeen == true)
        shell.surfaces[1]?.handle(.dismissed)
        #expect(!shell.isLookedAt)
        shell.show(asking)
        #expect(!shell.isLookedAt && audience.opens == 1)
    }

    /// The voice and the phone: each hears all, and one that leaves or is gone takes nothing from the other.
    @Test func severalListenAndEachHearsAll() {
        let world = World([inner], pointer: onInner), shell = shell(world), first = Audience(), waits = Happening("w", .waiting, .orange), done = Happening("d", .news, .green)
        var second: Audience? = Audience()
        defer { end(shell) }
        shell.join(first)
        second.map(shell.join)
        shell.join(first)
        #expect(shell.audience.count == 2 && first.news.count == 2 && second?.news.count == 1, "one that joins again is there once")
        shell.show(telling(waits))
        #expect(first.news.last?.new == [waits] && second?.news.last?.new == [waits])
        shell.surfaces[1]?.handle(.clicked)
        if let top = shell.surfaces[1]?.model.layout.top { world.pointer = CGPoint(x: top.x, y: top.y - 5) }
        shell.clicked()
        #expect([first.opens, second?.opens] == [1, 1] && [first.clicks, second?.clicks] == [1, 1])
        weak let gone = second
        second = nil
        #expect(gone == nil && shell.audience.count == 1, "nobody is held")
        let third = Audience()
        shell.join(third)
        shell.leave(first)
        shell.show(telling(waits, done))
        #expect(third.news.last?.new == [done] && first.news.last?.new == [waits] && shell.audience.count == 1)
    }

    /// A click elsewhere on the Mac says nothing of what the user sees here.
    @Test func onlyAClickInWhatIsOpenCounts() throws {
        let world = World([inner], pointer: onInner), shell = shell(world), audience = Audience()
        defer { end(shell) }
        shell.join(audience)
        let top = try #require(shell.surfaces[1]).model.layout.top
        world.pointer = CGPoint(x: top.x, y: top.y - 5)
        shell.clicked()
        #expect(audience.clicks == 0, "a click on the closed notch opens it")
        shell.show(asking)
        shell.clicked()
        #expect(audience.clicks == 1)
        world.pointer = CGPoint(x: top.x - 700, y: top.y - 700)
        shell.clicked()
        #expect(audience.clicks == 1)
    }

    @Test func aGlowIsThereWithoutABreathAndGivesWayToWhatLasts() {
        let world = World([inner, outer], pointer: onInner), shell = shell(world), waits = Happening("w", .waiting, .orange)
        defer { end(shell) }
        func glow(_ color: Color?, _ happenings: Happening...) { shell.show(HubSignal(title: "Hub", glance: HubSignal.busy(.ongoing).glance, happenings: happenings, glow: color)) }
        func edges() -> Set<Color?> { Set(shell.surfaces.values.map(\.model.edge)) }
        glow(.yellow)
        #expect(lit(shell) == [] && glowing(shell) == [1, 2] && edges() == [.yellow])
        glow(.red)
        #expect(lit(shell) == [] && glowing(shell) == [1, 2] && edges() == [.red])
        glow(.red, waits)
        #expect(lit(shell) == [1, 2])
        shell.surfaces.values.forEach { $0.light.end() }
        shell.arrange()
        #expect(edges() == [.orange], "who waits for the user goes before it")
        glow(.red)
        #expect(edges() == [.red])
        shell.lightsUp = false
        #expect(glowing(shell) == [] && edges() == [nil])
        shell.lightsUp = true
        shell.surfaces[1]?.handle(.clicked)
        #expect(glowing(shell) == [], "nothing over an open hub")
        shell.surfaces[1]?.handle(.dismissed)
        glow(nil)
        #expect(glowing(shell) == [] && edges() == [nil])
    }

    @Test func aLightForNewsEndsToo() {
        let world = World([inner], pointer: onInner), shell = shell(world)
        defer { end(shell) }
        shell.show(telling(Happening("d", .news, .green)))
        #expect(lit(shell) == [1])
        shell.lightsUp = false
        #expect(lit(shell) == [] && shell.surfaces[1]?.light.panel == nil)
    }

    @Test func withReduceMotionNothingBreathes() {
        let world = World([inner], pointer: onInner), shell = shell(world)
        defer { end(shell) }
        world.reducesMotion = true
        shell.show(telling(Happening("d", .news, .green)))
        #expect(lit(shell) == [] && shell.surfaces[1]?.model.edge == .green)
    }

    @Test(arguments: [false, true]) func withReduceMotionWhatLastsStandsStillToo(isReduced: Bool) {
        let world = World([inner], pointer: onInner), shell = shell(world)
        defer { end(shell) }
        world.reducesMotion = isReduced
        shell.show(HubSignal(title: "Hub", glance: HubSignal.busy(.ongoing).glance, glow: .yellow))
        let layers = shell.surfaces[1]?.light.panel?.contentView?.layer?.sublayers?.first?.sublayers ?? []
        #expect(layers.count == 3 && layers.allSatisfy { ($0.animation(forKey: BreathView.calmKey) == nil) == isReduced })
    }

    @Test func saysOnceThatSomethingIsAsked() {
        let world = World([inner], pointer: onInner), shell = shell(world)
        defer { end(shell) }
        shell.show(asking)
        var longer = asking
        longer.attention?.detail = "1 of 2"
        shell.show(longer) // more behind it: the same thing is in front
        #expect(world.spoken == ["Someone asks"])
        longer.attention?.id = UUID()
        shell.show(longer)
        longer.attention?.announcement = "It is over"
        shell.show(longer)
        shell.show(quiet)
        #expect(world.spoken == ["Someone asks", "Someone asks", "It is over"])
    }
}
