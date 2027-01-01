import Foundation
import Speech
import Testing
import TestSupport
@testable import VoiceProgram

/// What the script below says, each with the id it was asked with.
private enum Says {
    static let ready = #"echo "{\"ready\":{\"id\":\"$id\",\"seconds\":1.5}}""#
    static let finished = #"echo "{\"finished\":{\"id\":\"$id\"}}""#
    static let cancelled = #"echo "{\"cancelled\":{\"id\":\"$id\"}}""#
    static func failed(_ why: String) -> String { #"echo "{\"failed\":{\"id\":\"$id\",\"why\":\"\#(why)\"}}""# }
}

/// A script stands in for `notch-voice` and misbehaves as it is told.
@Suite(.timeLimit(.minutes(2)))
struct VoiceProgramTests {
    private let scratch: ScratchFolder

    init() throws { scratch = try ScratchFolder() }

    /// Writes down each start with its number, each request, and that it has left.
    private func voice(
        prepare: String = Says.ready, play: String = Says.finished, cancel: String = Says.cancelled, atTheEnd: String = ":", patience: VoiceProgram.Patience = .init()
    ) throws -> VoiceProgram {
        let script = """
        #!/bin/sh
        echo "start $$" >> '\(log.path)'
        env | grep -vE '^(PWD|SHLVL|_|OLDPWD)=' > '\(log.path)env'
        while read -r line; do
          id=${line#*'"id":"'}; id=${id%%'"'*}
          case $line in
          *prepare*) echo prepare >> '\(log.path)'; \(prepare) ;;
          *play*) echo play >> '\(log.path)'; \(play) ;;
          *cancel*) echo cancel >> '\(log.path)'; \(cancel) ;;
          esac
        done
        \(atTheEnd)
        echo left >> '\(log.path)'
        """
        try Data(script.utf8).write(to: scratch.file("voice"))
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scratch.file("voice").path)
        return VoiceProgram(scratch.file("voice"), [], patience: patience)
    }

    private var log: URL { scratch.file("log") }
    private var said: [String] { ((try? String(contentsOf: log, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init) }
    private var starts: [pid_t] { said.filter { $0.hasPrefix("start") }.compactMap { pid_t($0.dropFirst(6)) } }

    /// The one that was started as the first is 0.
    private func hasEnded(_ number: Int) -> Bool { starts.count > number && kill(starts[number], 0) != 0 }

    private func failure(_ act: () async throws -> Void) async -> SpeechFailure? {
        do { try await act() } catch { return error as? SpeechFailure }
        return nil
    }

    @Test func aSentenceIsMadeAndSaidByOneProgram() async throws {
        let voice = try voice()
        #expect(starts.isEmpty, "nothing runs before it is needed")
        let first = try await voice.prepare("One.")
        #expect(first.length == .seconds(1.5))
        try await voice.play(first)
        let second = try await voice.prepare("One.")
        #expect(second.id != first.id)
        try await voice.play(second)
        #expect(starts.count == 1 && said.dropFirst() == ["prepare", "play", "prepare", "play"])
    }

    @Test func oneAtATime() async throws {
        let voice = try voice(play: ":")
        let prepared = try await voice.prepare("One.")
        let playing = Task { try await voice.play(prepared) }
        #expect(await eventually { said.last == "play" })
        #expect(await failure { _ = try await voice.prepare("Two.") } == .busy)
        #expect(await failure { try await voice.play(prepared) } == .busy)
        playing.cancel()
        #expect(await failure { try await playing.value } == .cancelled)
        #expect(said.last == "cancel")
    }

    @Test(arguments: [
        ("text", .text), ("gone", .gone), ("busy", .busy), ("modelMissing", .model(.missing)), ("modelDamaged", .model(.damaged)), ("output", .output),
    ] as [(String, SpeechFailure)])
    func whatItSaysIsPassedOnAndItGoesOn(why: String, expected: SpeechFailure) async throws {
        let voice = try voice(prepare: Says.failed(why))
        for _ in 0..<4 { #expect(await failure { _ = try await voice.prepare("One.") } == expected) }
        #expect(starts.count == 1)
    }

    @Test(arguments: [
        "exit 0", "kill -9 $$", "echo nonsense", #"echo '{"sing":{}}'"#, #"echo "{\"ready\":{\"id\":\"$id\"}}""#, #"echo "{\"ready\":{\"id\":\"$id\",\"seconds\":1e300}}""#,
        #"echo "{\"ready\":{\"id\":\"$id\",\"seconds\":-1}}""#, Says.finished, Says.cancelled, Says.failed("engine"), Says.failed("because"),
        #"echo '{"finished":{"id":"4F1B0E4C-0A0B-4C0D-8E0F-0123456789AB"}}'"#,
    ])
    func aCrashOrAWrongAnswerIsTheFailureOfOneSentence(answer: String) async throws {
        let voice = try voice(prepare: "if [ -e '\(log.path)x' ]; then \(Says.ready); else touch '\(log.path)x'; \(answer); fi")
        #expect(await failure { _ = try await voice.prepare("One.") } == .breakdown)
        #expect(said.filter { $0 == "prepare" }.count == 1, "it is not asked again")
        _ = try await voice.prepare("Two.")
        #expect(starts.count == 2)
        #expect(await eventually { hasEnded(0) })
    }

    @Test(arguments: ["exit 1", Says.ready, Says.failed("engine")])
    func theSameWhileItSpeaks(answer: String) async throws {
        let voice = try voice(play: answer)
        let prepared = try await voice.prepare("One.")
        #expect(await failure { try await voice.play(prepared) } == .breakdown)
        #expect(await failure { try await voice.play(prepared) } == .gone)
        #expect(said.filter { $0 == "play" }.count == 1)
    }

    @Test func somethingSaidUnaskedEndsIt() async throws {
        let voice = try voice(prepare: Says.ready + "; " + Says.finished)
        let prepared = try await voice.prepare("One.")
        #expect(await eventually { hasEnded(0) })
        #expect(await eventually { await failure { try await voice.play(prepared) } == .gone })
    }

    @Test func threeInARowAndItIsLeftAloneUntilAskedAnew() async throws {
        let voice = try voice(prepare: "exit 1")
        for _ in 0..<3 { #expect(await failure { _ = try await voice.prepare("One.") } == .breakdown) }
        #expect(await failure { _ = try await voice.prepare("One.") } == .unusable)
        #expect(starts.count == 3)
        await voice.reset()
        #expect(await failure { _ = try await voice.prepare("One.") } == .breakdown)
        #expect(starts.count == 4)
    }

    @Test func whatIsSaidToItsEndMakesUpForFailures() async throws {
        let voice = try voice(prepare: "n=$(grep -c prepare '\(log.path)'); if [ $((n % 3)) = 0 ]; then \(Says.ready); else exit 1; fi")
        for _ in 0..<2 {
            for _ in 0..<2 { #expect(await failure { _ = try await voice.prepare("One.") } == .breakdown) }
            try await voice.play(voice.prepare("One."))
        }
    }

    @Test func aProgramThatIsNotThereIsAFailureToo() async {
        let voice = VoiceProgram(scratch.file("none"), model: scratch.file("model"), digest: "0")
        for _ in 0..<3 { #expect(await failure { _ = try await voice.prepare("One.") } == .breakdown) }
        #expect(await failure { _ = try await voice.prepare("One.") } == .unusable)
    }

    @Test func oneThatTakesTooLongIsEnded() async throws {
        var patience = VoiceProgram.Patience()
        patience.preparing = .seconds(3) // it has to have started by then
        let silent = try voice(prepare: "for _ in $(seq 200); do sleep 0.05; done", patience: patience)
        #expect(await failure { _ = try await silent.prepare("One.") } == .breakdown)
        #expect(await eventually { hasEnded(0) })
    }

    /// The sound has its own time, and a little more.
    @Test func theTimeToSpeakIsThatOfTheSound() async throws {
        var patience = VoiceProgram.Patience()
        patience.beyondTheSound = .milliseconds(300)
        let voice = try voice(play: ":", patience: patience)
        let prepared = try await voice.prepare("One."), began = ContinuousClock.now
        #expect(await failure { try await voice.play(prepared) } == .breakdown)
        #expect(ContinuousClock.now - began >= .milliseconds(1800))
    }

    // MARK: Cancelling

    private func cancelled(_ voice: VoiceProgram) async -> SpeechFailure? {
        let count = said.filter { $0 == "prepare" }.count
        let making = Task { _ = try await voice.prepare("One.") }
        #expect(await eventually { said.filter { $0 == "prepare" }.count > count })
        making.cancel()
        return await failure { try await making.value }
    }

    @Test func oneThatIsBeingMadeIsCancelled() async throws {
        let voice = try voice(prepare: ":")
        #expect(await cancelled(voice) == .cancelled)
        #expect(await cancelled(voice) == .cancelled)
        #expect(starts.count == 1 && said.last == "cancel")
    }

    /// The two words cross on their way.
    @Test func readyAfterItWasCancelledIsCancelled() async throws {
        let voice = try voice(prepare: "sleep 0.3; \(Says.ready)", patience: .init())
        #expect(await cancelled(voice) == .cancelled)
        #expect(said.last == "cancel" && starts.count == 1)
    }

    @Test func oneThatIsNotCancelledInTimeIsEnded() async throws {
        var patience = VoiceProgram.Patience()
        patience.cancelling = .milliseconds(300)
        let voice = try voice(prepare: ":", cancel: ":", patience: patience)
        #expect(await cancelled(voice) == .cancelled)
        #expect(await eventually { hasEnded(0) })
        #expect(await cancelled(voice) == .cancelled)
        #expect(starts.count == 2)
    }

    @Test func whoeverIsCancelledBeforeAsksNothing() async throws {
        let voice = try voice()
        let prepared = try await voice.prepare("One.")
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await voice.play(prepared)
        }
        #expect(await failure { try await task.value } == .cancelled)
        try await voice.play(prepared)
        #expect(said.filter { $0 == "play" }.count == 1)
    }

    // MARK: The end of the program

    @Test func oneThatHasEndedByItselfIsStartedAnew() async throws {
        let voice = try voice(prepare: Says.ready + "; exit 0")
        for count in 1...4 {
            let prepared = try await voice.prepare("One.")
            #expect(await eventually { hasEnded(count - 1) })
            #expect(await eventually { await failure { try await voice.play(prepared) } == .gone })
        }
        #expect(starts.count == 4, "and it is no failure")
    }

    /// It is about to go, and what it is asked then would be lost with it.
    @Test func oneThatHasRestedToTheLastIsNotAskedAnyMore() async throws {
        var patience = VoiceProgram.Patience()
        patience.resting = .zero
        let voice = try voice(patience: patience)
        for count in 1...3 {
            try await voice.play(voice.prepare("One."))
            #expect(starts.count == count)
        }
        #expect(await eventually { hasEnded(0) && hasEnded(1) })
        #expect(VoiceProgram.Patience().resting == .seconds(19))
    }

    /// Each word of its own begins its rest anew.
    @Test func oneThatHasJustSpokenIsAskedAgain() async throws {
        var patience = VoiceProgram.Patience()
        patience.resting = .seconds(3)
        let voice = try voice(patience: patience)
        try await Task.sleep(for: .milliseconds(3100))
        for _ in 0..<2 { try await voice.play(voice.prepare("One.")) }
        #expect(starts.count == 1)
    }

    /// Nothing of ours, and the one word that keeps its memory small.
    @Test func itGetsNoEnvironmentOfOurs() async throws {
        _ = try await voice().prepare("One.")
        #expect(try String(contentsOfFile: log.path + "env", encoding: .utf8) == "MallocLargeCache=0\n")
    }

    @Test func resetEndsWhatGoesOnAndTheProgram() async throws {
        let voice = try voice(prepare: ":")
        let making = Task { _ = try await voice.prepare("One.") }
        #expect(await eventually { said.last == "prepare" })
        await voice.reset()
        #expect(await failure { try await making.value } == .cancelled)
        #expect(await eventually { said.last == "left" })
        #expect(await eventually { hasEnded(0) })
    }

    @Test func oneThatDoesNotLeaveIsEnded() async throws {
        let voice = try voice(atTheEnd: "for _ in $(seq 200); do sleep 0.05; done")
        _ = try await voice.prepare("One.")
        await voice.reset()
        #expect(await eventually(tries: 5000) { hasEnded(0) })
        #expect(said.last == "prepare")
    }

    @Test func withTheHubGoneItLeaves() async throws {
        do {
            let voice = try voice()
            _ = try await voice.prepare("One.")
        }
        #expect(await eventually { said.last == "left" })
    }

    @Test func twoHubsHaveOneEach() async throws {
        let one = try voice(), other = try voice()
        let first = try await one.prepare("One."), second = try await other.prepare("Two.")
        #expect(starts.count == 2)
        kill(starts[0], SIGKILL)
        #expect(await eventually { await failure { try await one.play(first) } == .gone })
        try await other.play(second)
    }
}
