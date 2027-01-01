import Foundation
import Testing
import TestSupport
import VoiceTalk
@testable import notch_voice

/// The program itself, as the hub starts it. It makes no sound here.
@Suite(.timeLimit(.minutes(2)))
struct VoiceRunTests {
    private let box: VoiceBox
    private let id = "4F1B0E4C-0A0B-4C0D-8E0F-0123456789AB"

    init() throws { box = try VoiceBox() }

    private func prepare(_ text: String = "Claude needs you.", _ id: String? = nil) -> String { #"{"prepare":{"id":"\#(id ?? self.id)","text":"\#(text)"}}"# }
    private func play(_ id: String? = nil) -> String { #"{"play":{"id":"\#(id ?? self.id)"}}"# }
    private func answer(_ run: VoiceRun) async -> VoiceAnswer? { await run.line().flatMap { try? JSONDecoder().decode(VoiceAnswer.self, from: Data($0.utf8)) } }
    private var own: UUID { UUID(uuidString: id)! }

    @Test func aModelThatIsMissingOrAnotherOneIsNotUsed() async throws {
        let none = try box.run([box.scratch.file("none").path, VoiceBox.digest])
        none.say(prepare())
        #expect(await answer(none) == .failed(id: own, why: .modelMissing))
        try Data("no model".utf8).write(to: box.scratch.file("other"))
        let other = try box.run([box.scratch.file("other").path, VoiceBox.digest])
        other.say(prepare())
        #expect(await answer(other) == .failed(id: own, why: .modelDamaged))
        other.say(prepare("a\\nb"))
        #expect(await answer(other) == .failed(id: own, why: .text), "it goes on, and a text is looked at before the model")
    }

    /// The bytes are right, and there is nothing to run them with.
    @Test func withoutItsLibrariesItSaysSo() async throws {
        try FileManager.default.removeItem(at: box.contents.appending(path: "Frameworks"))
        try Data("abc".utf8).write(to: box.scratch.file("abc"))
        let run = try box.run([box.scratch.file("abc").path, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"])
        run.say(prepare())
        #expect(await answer(run) == .failed(id: own, why: .engine))
    }

    @Test func itEndsWithTheHubAndWithWhatItDoesNotUnderstand() async throws {
        let left = try box.run(["/none", "0"])
        left.hangUp()
        #expect(await left.status() == 0)
        let strange = try box.run(["/none", "0"])
        let began = ContinuousClock.now
        strange.say(play() + "\n{\"sing\":{}}\n" + play())
        #expect(await answer(strange) == .failed(id: own, why: .gone))
        #expect(await strange.line() == nil, "what comes behind it is not looked at")
        #expect(await strange.status() == 0)
        #expect(ContinuousClock.now - began < .seconds(15), "not for having nothing to do")
        let unasked = try box.run(["/none"])
        #expect(await unasked.status() == 64)
    }

    /// Asked of macOS itself: what the rules in `Confinement` come to.
    @Test func itMayReachNoNetworkAndWriteNothing() async throws {
        typealias Check = @convention(c) (pid_t, UnsafePointer<CChar>, Int32) -> Int32
        let place = try #require(dlsym(UnsafeMutableRawPointer(bitPattern: -2), "sandbox_check"))
        let isDenied = unsafeBitCast(place, to: Check.self)
        let run = try box.run(["/none", "0"])
        run.say(play())
        #expect(await answer(run) == .failed(id: own, why: .gone))
        for act in ["network-outbound", "network-inbound", "file-write-create", "file-write-data", "process-fork"] {
            #expect(isDenied(run.process.processIdentifier, act, 0) == 1, "\(act)")
        }
        #expect(isDenied(run.process.processIdentifier, "file-read-data", 0) == 0)
        #expect(isDenied(getpid(), "network-outbound", 0) == 0, "the question means what we think")
    }

    @Test(.enabled(if: VoiceBox.hasModel, "needs the libraries and the model: docs/voice.md"))
    func aSentenceFromTheFirstWordToTheEnd() async throws {
        let run = try box.run([VoiceBox.model.path, VoiceBox.digest, "--silent"])
        run.say(prepare())
        let made = await answer(run)
        guard case .ready(own, let seconds) = made else { Issue.record("not ready: \(String(describing: made))"); return }
        #expect(abs(seconds - 1.07) < 0.1)
        let began = ContinuousClock.now
        run.say(play())
        #expect(await answer(run) == .finished(id: own))
        #expect(ContinuousClock.now - began >= .seconds(1))
        // In the making, where it takes half a second, and in mid-word.
        let long = "Claude wants to push to a server, and it asks whether the branch may be merged, because the tests have passed and nobody has said a word."
        run.say(prepare(long))
        try await Task.sleep(for: .milliseconds(100))
        let asked = ContinuousClock.now
        run.say(#"{"cancel":{"id":"\#(id)"}}"#)
        #expect(await answer(run) == .cancelled(id: own))
        #expect(ContinuousClock.now - asked < .milliseconds(300))
        let third = UUID()
        run.say(prepare(long, third.uuidString))
        guard case .ready(third, _) = await answer(run) else { Issue.record("not ready again"); return }
        run.say(play(third.uuidString))
        run.say(#"{"cancel":{"id":"\#(third)"}}"#)
        #expect(await answer(run) == .cancelled(id: third))
        run.hangUp()
        #expect(await run.status() == 0)
    }

    @Test func oneDoesNotTouchAnother() async throws {
        let first = try box.run(["/none", "0"]), second = try box.run(["/none", "0"])
        first.say(play())
        #expect(await answer(first) == .failed(id: own, why: .gone))
        kill(first.process.processIdentifier, SIGKILL)
        #expect(await first.status() == -SIGKILL)
        second.say(play())
        #expect(await answer(second) == .failed(id: own, why: .gone))
    }
}

/// In the process of the tests, to look at the sound itself.
@Suite(.serialized, .enabled(if: VoiceBox.hasModel, "needs the libraries and the model: docs/voice.md"))
struct KokoroTests {
    private let maker: KokoroMaker

    init() throws { maker = KokoroMaker(model: VoiceBox.model, digest: VoiceBox.digest, parts: Parts(in: try Self.box.get().contents)) }

    private static let box = Result { try VoiceBox() }

    /// Loudness in twenty pieces of "Codex is done, in shop api.", as kokoro_onnx 0.6.1 says it with the same model.
    @Test func itSoundsAsKokoroOnnxDoes() async throws {
        let sound = try await maker.sound(of: "Codex is done, in shop api.")
        #expect(sound.samples.count == 57_344 && abs(sound.samples.map(abs).max()! - 0.8) < 1e-5)
        let size = sound.samples.count / 20
        let loudness = (0..<20).map { piece in
            (sound.samples[piece * size..<(piece + 1) * size].reduce(0) { $0 + $1 * $1 } / Float(size)).squareRoot()
        }
        for (own, theirs) in zip(loudness, Self.reference) { #expect(abs(own - theirs) < 0.005) }
    }

    private static let reference: [Float] = [
        0.080, 0.272, 0.206, 0.084, 0.134, 0.121, 0.098, 0.066, 0.001, 0.144, 0.196, 0.186, 0.166, 0.048, 0.143, 0.045, 0.166, 0.087, 0.035, 0.009,
    ]

    @Test func whatIsNoSpeechIsRefused() async throws {
        await #expect(throws: VoiceFault.text) { try await maker.sound(of: "[ ]") }
        await #expect(throws: VoiceFault.text, "more sounds than the model takes") { try await maker.sound(of: String(repeating: "777 ", count: 75)) }
    }

    @Test func aSentenceThatIsCancelledEndsInTheMiddle() async throws {
        _ = try await maker.sound(of: "Ready.")
        let long = Task { [maker] in try await maker.sound(of: String(repeating: "Claude wants to push to a server. ", count: 8)) }
        try await Task.sleep(for: .milliseconds(200))
        let asked = ContinuousClock.now
        long.cancel()
        await #expect(throws: VoiceFault.engine) { try await long.value }
        #expect(ContinuousClock.now - asked < .milliseconds(700), "it takes more than two seconds to its end")
        let early = Task { [maker] in
            withUnsafeCurrentTask { $0?.cancel() }
            return try await maker.sound(of: "Ready.")
        }
        await #expect(throws: VoiceFault.engine) { try await early.value }
    }
}
