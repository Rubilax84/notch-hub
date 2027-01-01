import Foundation
import Synchronization
import Testing
import TestSupport
import VoiceTalk
@testable import notch_voice

/// Does what it is told to, when it is told to. Cancelled, it goes on, as a library may for a moment.
private final class Worker: SoundMaker, SoundPlayer {
    private struct State {
        var texts: [String] = [], played: [Sound] = []
        var waiting: [CheckedContinuation<Result<Sound, VoiceFault>, Never>] = []
        var cancelled = 0
    }

    private let state = Mutex(State())

    var texts: [String] { state.withLock { $0.texts } }
    var played: [Sound] { state.withLock { $0.played } }
    var cancelled: Int { state.withLock { $0.cancelled } }
    var isBusy: Bool { state.withLock { !$0.waiting.isEmpty } }

    func sound(of text: String) async throws(VoiceFault) -> Sound {
        state.withLock { $0.texts.append(text) }
        return try await work()
    }

    func play(_ sound: Sound) async throws(VoiceFault) {
        state.withLock { $0.played.append(sound) }
        _ = try await work()
    }

    private func work() async throws(VoiceFault) -> Sound {
        let result = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in state.withLock { $0.waiting.append(continuation) } }
        } onCancel: {
            state.withLock { $0.cancelled += 1 }
        }
        return try result.get()
    }

    /// The first of those that are at it is done.
    func end(_ result: Result<Sound, VoiceFault> = .success(Sound(samples: []))) { state.withLock { $0.waiting.removeFirst() }.resume(returning: result) }
}

@Suite(.timeLimit(.minutes(1)))
struct DeskTests {
    private final class Heard: Sendable {
        private let all = Mutex<[VoiceAnswer]>([]), ends = Mutex(0)
        var answers: [VoiceAnswer] { all.withLock { $0 } }
        var ended: Int { ends.withLock { $0 } }
        func add(_ answer: VoiceAnswer) { all.withLock { $0.append(answer) } }
        func end() { ends.withLock { $0 += 1 } }
    }

    private let maker = Worker(), player = Worker(), clock = TestClock(), heard = Heard()
    private let desk: Desk
    private let a = UUID(), b = UUID()
    private let second = Sound(samples: [Float](repeating: 0, count: Sound.rate))

    init() {
        desk = Desk(maker: maker, player: player, clock: clock, rest: .seconds(20), say: { [heard] in heard.add($0) }, end: { [heard] in heard.end() })
    }

    private func answers(_ expected: [VoiceAnswer]) async -> Bool { await eventually { heard.answers == expected } }

    private func makeReady(_ id: UUID) async {
        await desk.take(.prepare(id: id, text: "x"))
        #expect(await eventually { maker.isBusy })
        maker.end(.success(second))
        #expect(await eventually { heard.answers.last == .ready(id: id, seconds: 1) })
    }

    private func beginPlaying(_ id: UUID) async {
        await makeReady(id)
        await desk.take(.play(id: id))
        #expect(await eventually { player.isBusy })
    }

    @Test func aSentenceIsMadeThenSaidAndThenAnother() async {
        await beginPlaying(a)
        #expect(maker.texts == ["x"] && player.played == [second])
        player.end()
        #expect(await answers([.ready(id: a, seconds: 1), .finished(id: a)]))
        await beginPlaying(b)
    }

    @Test func oneAtATime() async {
        await desk.take(.prepare(id: a, text: "x"))
        await desk.take(.prepare(id: b, text: "y"))
        await desk.take(.play(id: a))
        #expect(heard.answers == [.failed(id: b, why: .busy), .failed(id: a, why: .gone)], "while it is made")
        #expect(await eventually { maker.isBusy })
        maker.end(.success(second))
        #expect(await eventually { heard.answers.last == .ready(id: a, seconds: 1) })
        await desk.take(.play(id: a))
        await desk.take(.prepare(id: b, text: "y"))
        await desk.take(.play(id: a))
        #expect(heard.answers.suffix(2) == [.failed(id: b, why: .busy), .failed(id: a, why: .gone)], "while it is said")
    }

    @Test func theNextOneTakesThePlaceOfOneThatWasNotWanted() async {
        await makeReady(a)
        await makeReady(b)
        await desk.take(.play(id: a))
        #expect(heard.answers.last == .failed(id: a, why: .gone))
        await desk.take(.play(id: b))
        #expect(await eventually { player.isBusy })
        #expect(player.played.count == 1)
    }

    @Test func oneThatIsCancelledWhileItIsMadeIsNeverReady() async {
        await desk.take(.prepare(id: a, text: "x"))
        #expect(await eventually { maker.isBusy })
        await desk.take(.cancel(id: a))
        #expect(heard.answers == [.cancelled(id: a)] && maker.cancelled == 1)
        await desk.take(.prepare(id: b, text: "y"))
        #expect(await eventually { maker.texts == ["x", "y"] })
        maker.end(.success(second)) // that of the first
        #expect(await eventually { maker.isBusy })
        maker.end(.success(second))
        #expect(await answers([.cancelled(id: a), .ready(id: b, seconds: 1)]))
    }

    @Test func oneThatIsReadyCanBeCancelled() async {
        await makeReady(a)
        await desk.take(.cancel(id: a))
        await desk.take(.play(id: a))
        #expect(heard.answers.suffix(2) == [.cancelled(id: a), .failed(id: a, why: .gone)])
    }

    @Test func inMidWordItIsAnsweredOnceItIsSilent() async {
        await beginPlaying(a)
        await desk.take(.cancel(id: a))
        #expect(player.cancelled == 1 && heard.answers.last == .ready(id: a, seconds: 1))
        player.end()
        #expect(await eventually { heard.answers.last == .cancelled(id: a) })
    }

    @Test func cancellingWhatIsOverIsNotAnswered() async {
        await desk.take(.cancel(id: a))
        await desk.take(.prepare(id: b, text: "x"))
        #expect(await eventually { maker.isBusy })
        await desk.take(.cancel(id: a))
        #expect(maker.cancelled == 0, "the one that is made now is another")
        maker.end(.success(second))
        #expect(await answers([.ready(id: b, seconds: 1)]))
        await desk.take(.cancel(id: a))
        #expect(heard.answers == [.ready(id: b, seconds: 1)])
    }

    @Test func aFaultIsThatOfOneSentence() async {
        await desk.take(.prepare(id: a, text: "x"))
        #expect(await eventually { maker.isBusy })
        maker.end(.failure(.modelDamaged))
        #expect(await answers([.failed(id: a, why: .modelDamaged)]))
        await beginPlaying(b)
        player.end(.failure(.output))
        #expect(await eventually { heard.answers.last == .failed(id: b, why: .output) })
        await makeReady(a)
    }

    // MARK: The end

    private func rest(_ seconds: Int) async -> Int {
        clock.advance(by: .seconds(seconds))
        for _ in 0..<50 { await Task.yield() }
        return heard.ended
    }

    @Test func withNothingToDoTheProgramEnds() async {
        await desk.beginRest()
        #expect(await eventually { clock.sleeping == 1 })
        #expect(await rest(19) == 0)
        #expect(await rest(1) == 1)
    }

    @Test func itDoesNotEndWhileItIsAtWork() async {
        await desk.beginRest()
        #expect(await eventually { clock.sleeping == 1 })
        await desk.take(.prepare(id: a, text: "x"))
        #expect(await rest(100) == 0)
        #expect(await eventually { maker.isBusy })
        maker.end(.success(second))
        #expect(await eventually { clock.sleeping == 1 })
        #expect(await rest(19) == 0)
        await desk.take(.play(id: a))
        #expect(await rest(100) == 0)
        #expect(await eventually { player.isBusy })
        player.end()
        #expect(await eventually { clock.sleeping == 1 })
        #expect(await rest(19) == 0)
        #expect(await rest(1) == 1)
    }

    /// The timer has gone off, and before that was heard there is something to do.
    @Test func aWordInTheLastMomentCounts() async {
        let late = TestClock(hearsCancellation: false)
        let desk = Desk(maker: maker, player: player, clock: late, rest: .seconds(20), say: { [heard] in heard.add($0) }, end: { [heard] in heard.end() })
        await desk.beginRest()
        #expect(await eventually { late.sleeping == 1 })
        await desk.take(.prepare(id: a, text: "x"))
        late.advance(by: .seconds(20))
        for _ in 0..<50 { await Task.yield() }
        #expect(heard.ended == 0)
    }

    @Test func oneThatIsReadyAndNotAskedForDoesNotKeepIt() async {
        await makeReady(a)
        #expect(await eventually { clock.sleeping == 1 })
        #expect(await rest(20) == 1)
    }

    @Test func leavingWaitsForTheFadeAndForNothingElse() async {
        await desk.leave()
        await desk.take(.prepare(id: a, text: "x"))
        await desk.leave()
        #expect(await eventually { maker.isBusy })
        maker.end(.success(second))
        #expect(await eventually { heard.answers.last == .ready(id: a, seconds: 1) })
        await desk.leave()
        await desk.take(.play(id: a))
        #expect(await eventually { player.isBusy })
        let left = Heard()
        let leaving = Task { [desk] in
            await desk.leave()
            left.end()
        }
        #expect(await eventually { player.cancelled == 1 })
        for _ in 0..<50 { await Task.yield() }
        #expect(left.ended == 0)
        player.end()
        await leaving.value
    }
}
