import AppKit
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

private let note = Glance.Note(id: "n", title: "Checkout tests", state: "Waiting", color: .orange, stays: true)
private func signal(_ note: Glance.Note? = note, progress: Glance.Progress? = nil, label: String = "1 session waiting for you", happenings: [Happening] = []) -> HubSignal {
    HubSignal(title: "Hub", glance: Glance(urgency: .waiting, symbol: "hand.raised.fill", color: .orange, text: "1", words: "1 waiting", label: label, note: note, progress: progress), happenings: happenings)
}

struct ClosedWordsTests {
    private let work = Glance.Progress(0.429, .cyan, id: "p", title: "Export")
    private let asks = Attention(id: UUID(), title: "Look", announcement: "Someone asks")

    @Test func whatHappenedGoesBeforeWhatGoesOn() {
        #expect(signal(progress: work).telling == note && signal(nil).telling == nil)
        #expect(signal(nil, progress: work).telling == Glance.Note(id: "p", title: "Export", state: "42%", color: .cyan, stays: true))
        #expect(signal(progress: work).glance?.notes == ["n", "p"] && signal(nil).glance?.notes == [])
        var asking = signal()
        asking.attention = asks
        #expect(asking.telling == nil && asking.label == "Someone asks", "a dot says no names")
    }

    @Test func voiceOverHearsWhatItsStateAndHowMany() {
        #expect(signal().label == "Checkout tests, Waiting, 1 session waiting for you")
        #expect(signal(label: "Shop, Checkout tests, waits for you").label == "Shop, Checkout tests, waits for you", "nothing twice")
        #expect(signal(nil).label == "1 session waiting for you" && HubSignal.quiet.label == "Quiet")
    }

    @Test func theCapsuleIsAsWideAsTheSameWords() {
        func width(_ signal: HubSignal) -> CGFloat { SurfaceLayout(surface: .capsule(below: .zero), signal: signal).wordsWidth }
        let long = Glance.Note(id: "n", title: String(repeating: "Checkout ", count: 20), state: "Waiting", color: .orange)
        #expect(width(signal()) > width(signal(nil)) && width(signal()) < 200 && width(signal(long)) == 200)
        #expect(width(signal(waiting)) > width(signal()), "there is room for the time before it is said")
    }

    private let waiting = Glance.Note(id: "n", title: "Checkout tests", state: "Waiting", color: .orange, stays: true, since: Date(timeIntervalSince1970: 0))

    @Test(arguments: [(-5.0, "Waiting"), (59, "Waiting"), (60, "Waiting 1 min"), (299, "Waiting 4 min"), (7300, "Waiting 2 hr"), (200_000, "Waiting 2 days")])
    func saysHowLongFromTheFirstMinuteOn(elapsed: Double, expected: String) {
        let now = Date(timeIntervalSince1970: elapsed), locale = Locale(identifier: "en_US")
        #expect(waiting.stateWords(at: now, locale: locale) == expected && note.stateWords(at: now, locale: locale) == "Waiting")
    }
}

@MainActor @Suite(.serialized, .timeLimit(.minutes(1)))
struct ClosedSurfaceTests {
    private let screen = Report.notches[0].screen, hole = Report.notches[0].hole
    private final class Log { var words: [String] = [], visits: [HubVisit] = [], hands: [Bool] = [] }
    private let log = Log()

    private func make(_ signal: HubSignal = signal(), _ surface: Surface? = nil, opensElsewhere: Bool = true) -> SurfaceController {
        SurfaceController(
            screen: screen, surface: surface ?? .notch(hole), signal: signal, onChange: { _, _ in },
            onWords: { [log] in log.words.append($0); log.visits.append($1); return opensElsewhere }
        ) { _, _ in Text("Content") }
    }

    @Test func aClickOnTheWordsOpensThatVeryThing() {
        let elsewhere = make(), before = elsewhere.model.visit
        elsewhere.followWords()
        #expect(log.words == ["n"] && elsewhere.model.mode == .collapsed && elsewhere.model.visit == before)
        elsewhere.remove()
        let here = make(opensElsewhere: false)
        here.followWords()
        #expect(log.words == ["n", "n"] && here.model.mode == .pinned && log.visits.last == here.model.visit, "the page is opened for the visit that begins")
        here.followWords()
        #expect(log.words.count == 2, "it is open already")
        here.remove()
        let silent = make(signal(nil))
        silent.followWords()
        #expect(log.words.count == 2 && silent.model.mode == .pinned, "there is nothing to follow")
        silent.remove()
    }

    /// Where a click lands, asked of the window itself.
    @Test(arguments: [false, true]) func besideTheWordsTheHubOpens(isCapsule: Bool) async throws {
        let surface = make(signal(), isCapsule ? .capsule(below: CGPoint(x: screen.frame.midX, y: screen.frame.maxY)) : nil)
        defer { surface.remove() }
        let panel = try #require(surface.panel), form = surface.model.layout.closedForm
        try await Task.sleep(for: .milliseconds(400))
        func click(_ x: CGFloat, _ y: CGFloat) async throws {
            let point = CGPoint(x: form.minX + x - panel.frame.minX, y: form.maxY - y - panel.frame.minY)
            for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                panel.sendEvent(try #require(NSEvent.mouseEvent(with: kind, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)))
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        let words: [(CGFloat, CGFloat)] = isCapsule ? [(50, 13), (form.width - 25, 13)] : [(40, 40), (form.width - 40, 40)]
        for (count, place) in words.enumerated() {
            try await click(place.0, place.1)
            #expect(log.words.count == count + 1 && surface.model.mode == .collapsed, "\(place)")
        }
        try await click(isCapsule ? 18 : form.width / 2 + 10, isCapsule ? 13 : 40)
        #expect(log.words.count == 2 && surface.model.mode == .pinned)
    }

    /// The pointer is told to the window as macOS tells it, and nobody's cursor moves.
    @Test(.disabled("unstable: at times none of its made-up pointer events reaches the words, alone too")) func overTheWordsTheHubGivesTimeForAClick() async throws {
        let delays = SurfaceController.Delays(pointer: .init(rest: .milliseconds(20), restOnWords: .seconds(30), leave: .milliseconds(20)))
        let surface = SurfaceController(screen: screen, surface: .notch(hole), signal: signal(), delays: delays, onChange: { _, _ in }, showHand: { [log] in log.hands.append($0) }) { _, _ in Text("Content") }
        defer { surface.remove() }
        let panel = try #require(surface.panel), view = try #require(panel.contentView), form = surface.model.layout.closedForm
        func event(_ x: CGFloat, enters: Bool) throws -> NSEvent {
            let place = CGPoint(x: form.minX + x - panel.frame.minX, y: form.maxY - 40 - panel.frame.minY), now = ProcessInfo.processInfo.systemUptime
            guard enters else {
                return try #require(NSEvent.mouseEvent(with: .mouseMoved, location: place, modifierFlags: [], timestamp: now, windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0))
            }
            let area = unsafeBitCast(try #require(view.trackingAreas.first), to: Int.self)
            return try #require(NSEvent.enterExitEvent(with: .mouseEntered, location: place, modifierFlags: [], timestamp: now, windowNumber: panel.windowNumber, context: nil, eventNumber: 0, trackingNumber: area, userData: nil))
        }
        #expect(await eventually { !view.trackingAreas.isEmpty })
        for (x, hands) in [(40, [true]), (form.width - 40, [true, false, true])] {
            // Told again until it is heard: a busy Mac takes its time to lay the words out.
            #expect(try await eventually(tries: 200) {
                if log.hands.isEmpty { view.mouseEntered(with: try event(x, enters: true)) }
                view.mouseMoved(with: try event(x, enters: false))
                try await Task.sleep(for: .milliseconds(10))
                return log.hands == hands
            }, "\(x)")
            try await Task.sleep(for: .milliseconds(200))
            #expect(surface.model.mode == .collapsed, "\(x)")
        }
        // Beside them it opens, which also tells that the pointer was heard at all.
        view.mouseMoved(with: try event(form.width / 2 + 10, enters: false))
        #expect(await eventually { surface.model.mode == .peeking })
        #expect(log.hands == [true, false, true, false])
    }

    @Test func voiceOverHasBothWays() async throws {
        let surface = make(opensElsewhere: false)
        defer { surface.remove() }
        let panel = try #require(surface.panel)
        let element = try #require(AccessibleTree(panel).button("Checkout tests, Waiting, 1 session waiting for you"))
        let actions = element.value(forKey: "accessibilityCustomActions") as? [NSAccessibilityCustomAction] ?? []
        #expect(actions.map(\.name) == ["Open Checkout tests"])
        element.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
        #expect(log.words.isEmpty && surface.model.mode == .pinned)
        surface.handle(.dismissed)
        _ = actions.first?.handler?()
        #expect(log.words == ["n"])
    }

    /// The state stands whole at its end however long the rest is.
    @Test func onlyWhatItIsAboutIsCut() async throws {
        let narrow = try #require(Report.notches.min { $0.gap.width < $1.gap.width })
        func state(_ title: String) async throws -> CGRect {
            let signal = signal(.init(id: "n", title: title, state: "Overloaded", color: .orange))
            let surface = SurfaceController(screen: narrow.screen, surface: .notch(narrow.hole), signal: signal, onChange: { _, _ in }) { _, _ in Text("Content") }
            defer { surface.remove() }
            try await Task.sleep(for: .milliseconds(400))
            let form = surface.model.layout.closedForm, strip = CGRect(x: form.minX, y: form.minY + 2, width: form.width, height: 17)
            let drawing = try Drawing(#require(surface.panel))
            return try #require(drawing.bounds(in: strip) { $0.redComponent > 0.7 && $0.blueComponent < 0.4 })
        }
        let short = try await state("A")
        #expect(try await state(String(repeating: "Rechnungsadressen", count: 5)) == short && short.width > 60)
    }

    @Test func theEdgeStaysForWhatLasts() {
        let done = Happening("d", .news, .green), low = Happening("l", .warning, .yellow), failed = Happening("f", .failure, .red), waits = Happening("w", .waiting, .orange)
        let surface = make()
        defer { surface.remove() }
        func edge(_ all: [Happening]) -> Color? {
            surface.model.signal = signal(happenings: all)
            return surface.model.edge
        }
        #expect(edge([]) == nil && edge([done, low]) == nil && edge([done, failed]) == .red && edge([failed, waits]) == .orange)
        surface.model.light = .breathing
        #expect(surface.model.edge == nil)
        surface.model.light = .still(.green)
        #expect(surface.model.edge == .green)
        surface.handle(.clicked)
        surface.model.light = .none
        #expect(surface.model.edge == nil, "an open hub has none")
    }

    @Test func lightsUpOnlyWhereSomebodyCanSeeIt() {
        let surface = make(), waits = Happening("w", .waiting, .orange)
        defer { surface.remove() }
        surface.model.isAwake = false
        surface.shine(for: waits, isStill: false)
        #expect(surface.light.panel == nil)
        surface.model.isAwake = true
        surface.shine(for: waits, isStill: false)
        #expect(surface.light.panel != nil && surface.model.light == .breathing)
        surface.update(screen: screen, surface: .notch(hole), signal: signal(happenings: [waits]))
        #expect(surface.light.panel != nil, "the form is the same")
        surface.update(screen: screen, surface: .notch(hole), signal: signal(nil))
        #expect(surface.light.panel == nil && surface.model.light == .none)
        surface.shine(for: waits, isStill: false)
        surface.handle(.pointerRested)
        #expect(surface.light.panel == nil)
        surface.shine(for: waits, isStill: false)
        #expect(surface.light.panel == nil && surface.model.light == .none)
    }
}
