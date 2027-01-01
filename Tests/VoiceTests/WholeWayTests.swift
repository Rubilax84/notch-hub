import Announcing
import Foundation
import Speech
import SpokenWords
import Testing
import TestSupport
@testable import VoiceProgram

/// The hub's side and the program itself, together.
@Suite(.timeLimit(.minutes(1)))
struct WholeWayTests {
    private let box: VoiceBox

    init() throws { box = try VoiceBox() }

    private func failure(_ act: () async throws -> Void) async -> SpeechFailure? {
        do { try await act() } catch { return error as? SpeechFailure }
        return nil
    }

    /// From what has happened to the last sample, with the real program. Nothing is heard of it.
    @MainActor @Test(.enabled(if: VoiceBox.hasModel, "needs the libraries and the model: docs/voice.md"))
    func whatHappensIsSaid() async {
        let voice = VoiceProgram(box.program, [VoiceBox.model.path, VoiceBox.digest, "--silent"], patience: .init())
        let announcer = Announcer(voice, FakeRoom()) { .init(topics: [.needed, .done], saysNames: true) }
        let card = Telling.card("c", Spoken(.needed) { SpokenPhrase("Claude is asking to run git push", "in shop") }), done = Telling.happening("d", Spoken(.done) { SpokenPhrase("Codex is done", nil) }, weight: 0)
        announcer.hear([done], of: [card, done], isSeen: false)
        #expect(!announcer.isResting)
        #expect(await eventually(tries: 20_000) { announcer.isResting } && announcer.trouble == nil)
        await announcer.end()
    }

    @Test func aModelThatIsNotRightIsToldAsSuch() async throws {
        try Data("no model".utf8).write(to: box.scratch.file("other"))
        let damaged = VoiceProgram(box.program, model: box.scratch.file("other"), digest: VoiceBox.digest)
        for _ in 0..<4 { #expect(await failure { _ = try await damaged.prepare("One.") } == .model(.damaged)) }
        let missing = VoiceProgram(box.program, model: box.scratch.file("none"), digest: VoiceBox.digest)
        #expect(await failure { _ = try await missing.prepare("One.") } == .model(.missing))
        #expect(await failure { _ = try await missing.prepare("One.\nTwo.") } == .text)
    }

    @Test(.enabled(if: VoiceBox.hasModel, "needs the libraries and the model: docs/voice.md"))
    func aSentenceIsSaidAndAnotherCancelled() async throws {
        let voice = VoiceProgram(box.program, [VoiceBox.model.path, VoiceBox.digest, "--silent"], patience: .init())
        let first = try await voice.prepare("Claude needs you.")
        try await voice.play(first)
        #expect(await failure { try await voice.play(first) } == .gone)
        let making = Task { _ = try await voice.prepare("Claude wants to push to a server, in notch hub.") }
        try await Task.sleep(for: .milliseconds(100))
        making.cancel()
        #expect(await failure { try await making.value } == .cancelled)
        let second = try await voice.prepare("Claude wants to push to a server, in notch hub."), began = ContinuousClock.now
        let playing = Task { try await voice.play(second) }
        try await Task.sleep(for: .milliseconds(200))
        playing.cancel()
        #expect(await failure { try await playing.value } == .cancelled)
        #expect(ContinuousClock.now - began < second.length)
    }
}
