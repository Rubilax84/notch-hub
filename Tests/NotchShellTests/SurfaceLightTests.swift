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

    private func make() -> SurfaceLight {
        surface.isReleasedWhenClosed = false
        return SurfaceLight(sleep: { [time] in try await time.sleep($0) }, tell: { [log] in log.phases.append($0) })
    }

    private func breathe(_ light: SurfaceLight, _ what: Happening, isStill: Bool = false) {
        light.breathe(what, around: shape, form, below: -19018, behind: surface, isStill: isStill)
    }

    @Test(arguments: [(waits, 2.9), (done, 2.5)]) func breathesOnceAndIsGone(what: Happening, fades: Double) async throws {
        let light = make()
        breathe(light, what)
        let panel = try #require(light.panel)
        #expect(log.phases == [.breathing] && panel.isVisible && panel.contentView is BreathView)
        #expect(panel.ignoresMouseEvents, "every click goes to what lies below")
        #expect(panel.frame.maxY == -19018 && panel.frame.contains(CGRect(x: form.minX - 47, y: form.minY - 47, width: form.width + 94, height: 99)), "room for the glow, but none on the display above")
        #expect(await eventually { time.asked == [.seconds(fades)] })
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
