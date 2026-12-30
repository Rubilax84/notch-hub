import AppKit
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

private let waits = Happening("a", .waiting, .orange), done = Happening("b", .news, .green), failed = Happening("c", .failure, .red)

/// Time passes only when the test says so.
private final class Waits: @unchecked Sendable { // behind the lock
    private let lock = NSLock()
    private var all: [(Duration, AsyncStream<Never>.Continuation)] = []

    var asked: [Duration] { lock.withLock { all.map(\.0) } }
    func pass() { lock.withLock { all.last?.1 }?.finish() }
    func sleep(_ duration: Duration) async throws {
        let stream = AsyncStream<Never> { continuation in lock.withLock { all.append((duration, continuation)) } }
        for await _ in stream {}
    }
}

@MainActor @Suite(.timeLimit(.minutes(1)))
struct SurfaceLightTests {
    private final class Log { var phases: [SurfaceLight.Phase] = [] }
    private let time = Waits(), log = Log()
    private let form = CGRect(x: -19370.5, y: -19070, width: 253, height: 52)
    private let shape = NotchShape(flare: 6, bottomRadius: 9, roundsTop: false)
    private let surface = NSWindow(contentRect: CGRect(x: -19370, y: -19070, width: 253, height: 52), styleMask: .borderless, backing: .buffered, defer: false)

    private var place: LightPlace { LightPlace(shape: shape, form: form, top: -19018) }

    private func make() -> SurfaceLight {
        surface.isReleasedWhenClosed = false
        return SurfaceLight(sleep: { [time] in try await time.sleep($0) }, tell: { [log] in log.phases.append($0) })
    }

    private func breathe(_ light: SurfaceLight, _ what: Happening, isStill: Bool = false) {
        light.breathe(what, at: place, behind: surface, isStill: isStill)
    }

    @Test func breathesOnceAndIsGone() async throws {
        let light = make()
        breathe(light, done)
        let panel = try #require(light.panel)
        #expect(log.phases == [.breathing] && panel.isVisible && panel.contentView is BreathView)
        #expect(panel.ignoresMouseEvents, "every click goes to what lies below")
        #expect(panel.frame.maxY == -19018 && panel.frame.contains(CGRect(x: form.minX - 99, y: form.minY - 99, width: form.width + 198, height: 151)), "room for the glow, but none on the display above")
        #expect(await eventually { time.asked == [.seconds(Breath.fade)] })
        time.pass()
        #expect(await eventually { time.asked.count == 2 } && log.phases == [.breathing, .none] && light.panel != nil, "what stays comes while the light goes")
        time.pass()
        #expect(await eventually { light.panel == nil })
        #expect(await eventually { !panel.isVisible }, "nothing is left to be drawn")
    }

    @Test func withReduceMotionOnlyTheEdgeComesAndGoes() async {
        let light = make()
        breathe(light, done, isStill: true)
        #expect(log.phases == [.still(.green)] && light.panel == nil)
        #expect(await eventually { time.asked == [SurfaceLight.stillness] })
        time.pass()
        #expect(await eventually { log.phases == [.still(.green), .none] } && time.asked.count == 1)
    }

    @Test func severalAtOnceAreOneLight() throws {
        let light = make()
        breathe(light, failed)
        let first = try #require(light.panel)
        breathe(light, done)
        breathe(light, failed)
        #expect(light.panel === first && log.phases == [.breathing])
        breathe(light, waits)
        #expect(light.panel !== first && light.panel != nil && log.phases == [.breathing, .none, .breathing], "but not over what matters more")
        light.end()
        breathe(light, done)
        #expect(light.panel != nil, "that one is over")
        light.end()
    }

    @Test func whatLastsKeepsItsLight() async throws {
        let light = make()
        breathe(light, waits)
        let panel = try #require(light.panel)
        light.rest(.orange, at: place, behind: surface, isStill: false)
        for count in 1...2 {
            #expect(await eventually { time.asked.count == count })
            time.pass()
        }
        #expect(await eventually { log.phases == [.breathing, .none] })
        try await Task.sleep(for: .milliseconds(50))
        light.rest(.orange, at: place, behind: surface, isStill: false)
        #expect(light.panel === panel && panel.isVisible, "the breath has become the glow")
        light.rest(nil, at: place, behind: surface, isStill: false)
        #expect(light.panel == nil && time.asked.count == 2)
        #expect(await eventually { !panel.isVisible })
    }

    @Test func whatLastedBeforeTheStartGlowsWithoutABreath() throws {
        let light = make()
        light.rest(.red, at: place, behind: surface, isStill: false)
        let first = try #require(light.panel)
        #expect(log.phases.isEmpty && time.asked.isEmpty && first.ignoresMouseEvents)
        light.rest(.red, at: place, behind: surface, isStill: false)
        #expect(light.panel === first)
        light.rest(.orange, at: place, behind: surface, isStill: false)
        let second = try #require(light.panel)
        light.rest(.orange, at: LightPlace(shape: shape, form: form.insetBy(dx: 0, dy: 8), top: -19018), behind: surface, isStill: false)
        #expect(second !== first && light.panel !== second && light.panel != nil, "another colour, then another form")
        light.end()
        #expect(light.panel == nil)
    }

    /// What the glow is told to do for as long as it is there, by layer.
    private func calm(_ light: SurfaceLight) -> [CAKeyframeAnimation] {
        ((light.panel?.contentView as? BreathView)?.layer?.sublayers?.first?.sublayers ?? []).compactMap { $0.animation(forKey: BreathView.calmKey) as? CAKeyframeAnimation }
    }

    @Test func whatLastsBreathesSlowlyForAsLongAsItDoes() throws {
        let light = make()
        light.rest(.yellow, at: place, behind: surface, isStill: false)
        let breaths = calm(light)
        #expect(breaths.count == 3 && breaths.allSatisfy { $0.repeatCount == .infinity && $0.duration == Breath.calmLength })
        let layers = try #require((light.panel?.contentView as? BreathView)?.layer?.sublayers?.first?.sublayers)
        #expect(layers.allSatisfy { $0.shouldRasterize }, "blurred once, and not again for each picture")
        for breath in breaths {
            let values = try #require(breath.values as? [Double])
            let brightest = try #require(values.max())
            #expect(values.first == brightest && abs(values[values.count - 1] - brightest) < 0.0001 && values[20] < brightest - 0.1, "from its brightest and back, without a leap")
        }
        light.end()
    }

    @Test func aBreathThatLastsGoesOverIntoTheSlowOnes() async throws {
        let light = make()
        breathe(light, waits)
        light.rest(.orange, at: place, behind: surface, isStill: false)
        for count in 1...2 {
            #expect(await eventually { time.asked.count == count } && calm(light).isEmpty, "not while the first is under way")
            time.pass()
        }
        #expect(await eventually { calm(light).count == 3 })
        light.end()
    }

    @Test func withReduceMotionTheGlowStandsStill() throws {
        let light = make()
        light.rest(.red, at: place, behind: surface, isStill: true)
        let still = try #require(light.panel)
        #expect(calm(light).isEmpty)
        light.rest(.red, at: place, behind: surface, isStill: false)
        #expect(light.panel !== still && calm(light).count == 3, "turned off meanwhile")
        light.rest(.red, at: place, behind: surface, isStill: true)
        #expect(calm(light).isEmpty && light.panel != nil)
        light.end()
    }

    @Test func theGlowComesBackAfterABreathForSomethingElse() async throws {
        let light = make()
        light.rest(.red, at: place, behind: surface, isStill: false)
        breathe(light, done)
        let breath = try #require(light.panel)
        light.rest(.red, at: place, behind: surface, isStill: false)
        #expect(light.panel === breath, "it is not disturbed")
        for count in 1...2 {
            #expect(await eventually { time.asked.count == count })
            time.pass()
        }
        #expect(await eventually { light.panel != nil && light.panel !== breath })
        light.end()
    }

    @Test func aBreathForWhatIsOverEnds() {
        let light = make()
        breathe(light, waits)
        light.rest(nil, at: place, behind: surface, isStill: false)
        #expect(light.panel == nil && log.phases == [.breathing, .none])
    }

    /// In a window that is still being made the view has no size: the mask kept the inside, and the glow lay under the black surface.
    @Test func theLightLiesOutsideOfTheForm() throws {
        let light = make()
        breathe(light, waits)
        let view = try #require(light.panel?.contentView as? BreathView), mask = try #require(view.layer?.sublayers?.first?.mask as? CAShapeLayer), path = try #require(mask.path)
        let inside = CGPoint(x: view.bounds.midX, y: view.bounds.maxY - 20), below = CGPoint(x: view.bounds.midX, y: 20)
        #expect(!path.contains(inside, using: .evenOdd) && path.contains(below, using: .evenOdd))
        light.end()
    }

    @Test func endsAtOnceAndOnlyOnce() async throws {
        let light = make()
        light.end()
        #expect(log.phases.isEmpty)
        breathe(light, waits)
        #expect(await eventually { time.asked.count == 1 })
        light.end()
        time.pass()
        try await Task.sleep(for: .milliseconds(50))
        #expect(light.panel == nil && log.phases == [.breathing, .none] && time.asked.count == 1, "the rest of it does not go on")
    }
}

@MainActor @Suite(.timeLimit(.minutes(1)))
struct PointerRestTests {
    private final class Log { var events: [NotchEvent] = [] }
    private let log = Log()
    /// What must not be over in a test takes half a minute, so that a busy Mac changes nothing.
    private func make(rest: Duration = .milliseconds(20), restOnWords: Duration = .seconds(30)) -> PointerRest {
        PointerRest(.init(rest: rest, restOnWords: restOnWords, leave: .milliseconds(20))) { [log] in log.events.append($0) }
    }

    /// The system tells of the two in either order.
    @Test(arguments: [true, false]) func onTheWordsThereIsTimeForAClick(wordsFirst: Bool) async throws {
        let pointer = make()
        if wordsFirst { pointer.moved(isOnWords: true) }
        pointer.moved(isInside: true)
        if !wordsFirst { pointer.moved(isOnWords: true) }
        try await Task.sleep(for: .milliseconds(150))
        #expect(log.events.isEmpty)
        pointer.stop()
    }

    @Test func whoeverStaysOnTheWordsWantsTheHub() async throws {
        let pointer = make(rest: .seconds(30), restOnWords: .milliseconds(20))
        pointer.moved(isInside: true)
        pointer.moved(isOnWords: true)
        #expect(await eventually { log.events == [.pointerRested] })
    }

    @Test func besideTheWordsItIsAsBefore() async throws {
        let pointer = make()
        pointer.moved(isInside: true)
        pointer.moved(isOnWords: true)
        pointer.moved(isOnWords: false)
        #expect(await eventually { log.events == [.pointerRested] })
    }

    @Test(arguments: [true, false]) func leavingIsLeaving(wordsFirst: Bool) async throws {
        let pointer = make()
        pointer.moved(isInside: true)
        pointer.moved(isOnWords: true)
        if wordsFirst { pointer.moved(isOnWords: false) }
        pointer.moved(isInside: false)
        if !wordsFirst { pointer.moved(isOnWords: false) }
        #expect(await eventually { log.events == [.pointerLeft] })
        pointer.moved(isInside: true) // the words may have gone under it without a word
        #expect(await eventually { log.events == [.pointerLeft, .pointerRested] })
    }

    @Test func theWordsMayGoWithoutAWord() async throws {
        let pointer = make()
        pointer.moved(isOnWords: true)
        try await Task.sleep(for: .milliseconds(100))
        #expect(log.events.isEmpty, "it is not inside yet")
        pointer.moved(isInside: true)
        pointer.moved(isInside: false)
        pointer.moved(isInside: true)
        #expect(await eventually { log.events == [.pointerRested] })
    }

    @Test func stoppedItSaysNothing() async throws {
        let pointer = make()
        pointer.moved(isInside: true)
        pointer.stop()
        try await Task.sleep(for: .milliseconds(100))
        #expect(log.events.isEmpty)
    }
}
