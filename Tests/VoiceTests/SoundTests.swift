import Foundation
import Testing
import TestSupport
import VoiceTalk
@testable import notch_voice

struct SoundTests {
    @Test func theSilenceAtBothEndsGoes() {
        let hum = (0..<24_000).map { sin(Float($0) / 10) / 2 }
        let trimmed = Sound(samples: [Float](repeating: 0, count: 10_240) + hum + [Float](repeating: 0.0001, count: 10_000)).trimmed()
        // Whole frames of 512, half a window before the first sound and behind the last.
        #expect(trimmed.samples.count == 25_600)
        #expect(trimmed.samples.prefix(512).allSatisfy { $0 == 0 } && trimmed.samples[512] == hum[0] && trimmed.samples[588] == hum[76])
    }

    @Test(arguments: [[], [0], [Float](repeating: 0, count: 5000)] as [[Float]])
    func silenceStaysAsItIs(samples: [Float]) { #expect(Sound(samples: samples).trimmed().levelled().samples == samples) }

    @Test func theLoudestSampleIsAsLoudInEachSentence() {
        #expect(Sound(samples: [0.1, -0.2]).levelled().samples == [0.4, -0.8])
        #expect(Sound(samples: [1, 0.5]).levelled().samples == [0.8, 0.4])
        #expect(Sound(samples: [Float](repeating: 0, count: 12_000)).seconds == 0.5)
    }

    @Test func aVoiceHasARowForEachLength() throws {
        let rows = (0..<3).flatMap { [Float](repeating: Float($0), count: VoiceStyle.width) }
        let style = try #require(VoiceStyle(rows.withUnsafeBytes { Data($0) }))
        #expect([1, 2, 3, 4, 510].map { style.row(for: $0).first } == [0, 1, 2, 2, 2])
        #expect(style.row(for: 3).count == VoiceStyle.width)
        #expect(VoiceStyle(Data()) == nil && VoiceStyle(Data(count: 1023)) == nil)
    }
}

struct TapeTests {
    private func read(_ tape: Tape, _ count: Int) -> (samples: [Float], isOver: Bool) {
        var room = [Float](repeating: 9, count: count)
        let isOver = room.withUnsafeMutableBufferPointer { tape.read(into: $0) }
        return (room, isOver)
    }

    @Test func silenceTheSoundAndSilence() {
        let tape = Tape(Sound(samples: [0.5, 0.6, 0.7]), lead: 2, tail: 3)
        #expect(read(tape, 4) == ([0, 0, 0.5, 0.6], false))
        #expect(read(tape, 3) == ([0.7, 0, 0], false))
        #expect(read(tape, 1) == ([0], true))
        #expect(read(tape, 2) == ([0, 0], true))
    }

    @Test func aWordThatIsLetGoFadesAndDoesNotClick() {
        let tape = Tape(Sound(samples: [Float](repeating: 0.8, count: 48_000)), lead: 0, tail: 100)
        #expect(read(tape, 1000) == ([Float](repeating: 0.8, count: 1000), false))
        tape.letGo()
        let (fading, isOver) = read(tape, Tape.fade + 99)
        let steps = zip([0.8] + fading, fading).map { $0 - $1 }
        #expect(steps.allSatisfy { $0 >= 0 && $0 < 0.002 } && fading[Tape.fade...].allSatisfy { $0 == 0 } && !isOver)
        #expect(read(tape, 1).isOver)
    }

    @Test func lettingGoDoesNotMakeItLonger() {
        let short = Tape(Sound(samples: [0.5, 0.5]), lead: 0, tail: 1)
        short.letGo()
        #expect(read(short, 3).isOver)
        let silent = Tape(Sound(samples: [Float](repeating: 0.5, count: 48_000)), lead: 24_000, tail: 0)
        _ = read(silent, 10)
        silent.letGo()
        #expect(read(silent, Tape.fade) == ([Float](repeating: 0, count: Tape.fade), true), "it was not heard yet")
    }

    @Test func playingEndsAsWhoeverSaysItFirst() {
        let heard = PlayEnd(), broken = PlayEnd()
        heard.tell(true)
        heard.tell(false)
        broken.tell(false)
        broken.tell(true)
        #expect(heard.wait(1) && !broken.wait(1) && !PlayEnd().wait(0.01))
    }
}

struct StopperTests {
    @Test func whatWasStoppedBeforeDoesNotBegin() {
        let stopper = Stopper()
        stopper.stop()
        var hasBegun = false
        #expect(stopper.during({ hasBegun = true; return 1 }, end: {}) == nil)
        #expect(!hasBegun && stopper.isStopped)
    }

    @Test func theWorkIsEndedWhileItRunsAndNotAfterwards() {
        let stopper = Stopper(), ended = PlayEnd()
        #expect(stopper.during({ stopper.stop(); return ended.wait(1) }, end: { ended.tell(true) }) == true)
        let later = Stopper(), touched = PlayEnd()
        #expect(later.during({ 1 }, end: { touched.tell(true) }) == 1)
        later.stop()
        #expect(!touched.wait(0.01), "what it would use is gone")
    }
}

struct MappedFileTests {
    @Test func onlyAFileWithSomethingInIt() throws {
        let scratch = try ScratchFolder()
        try Data("abc".utf8).write(to: scratch.file("a"))
        try Data().write(to: scratch.file("empty"))
        try FileManager.default.createSymbolicLink(at: scratch.file("link"), withDestinationURL: scratch.file("a"))
        #expect(MappedFile(scratch.file("a"))?.digest == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(["empty", "link", "none"].allSatisfy { MappedFile(scratch.file($0)) == nil } && MappedFile(scratch.url) == nil)
    }
}

/// With the real device of this Mac, and nothing to be heard. It wakes headphones, so it runs only when asked for.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["NOTCH_VOICE_DEVICE"] != nil, "opens the sound of this Mac: NOTCH_VOICE_DEVICE=1"))
struct SpeakerTests {
    private final class Change: Sendable {
        let act: @Sendable () -> Void
        init(after time: Double, _ act: @escaping @Sendable () -> Void) {
            self.act = act
            DispatchQueue.global().asyncAfter(deadline: .now() + time) { [weak self] in self?.act() }
        }
    }

    private func time(_ act: () async throws -> Void) async rethrows -> Double {
        let began = ContinuousClock.now
        try await act()
        return (ContinuousClock.now - began) / .seconds(1)
    }

    private let second = Sound(samples: [Float](repeating: 0, count: Sound.rate))

    @Test func itTakesTheTimeOfTheSound() async throws {
        let taken = try await time { try await Speaker().play(second) }
        #expect(taken >= 1 && taken < 2)
    }

    @Test func cancelledItIsSilentSoon() async throws {
        let taken = try await time {
            let playing = Task { try await Speaker().play(second) }
            try await Task.sleep(for: .milliseconds(300))
            playing.cancel()
            try await playing.value
        }
        #expect(taken < 0.9)
    }

    @Test func anotherDeviceEndsTheSentence() async {
        let taken = await time {
            await #expect(throws: VoiceFault.output) { try await Speaker(watch: { Change(after: 0.2, $0) }).play(second) }
        }
        #expect(taken < 0.9)
    }
}
