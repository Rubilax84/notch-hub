import Foundation
import Speech
import VoiceTalk

/// Speaks through `notch-voice`, a program of our own in the app, which holds the model in its memory. It is started for the first sentence and
/// ends by itself when it was not needed for a while. Whatever goes wrong in it is the failure of one sentence and nothing more.
public actor VoiceProgram: Speaking {
    /// How long it may take. What is longer has broken down.
    struct Patience {
        var preparing = Duration.seconds(30) // about half a second on a quiet Mac
        var beyondTheSound = Duration.seconds(5)
        var cancelling = Duration.seconds(2)
        /// A second before it goes by itself. What it is asked just then would be lost with it.
        var resting = VoiceRest.time - .seconds(1)
    }

    private struct Waiting {
        enum Step { case preparing, playing }
        let id: UUID
        let step: Step
        let answer: CheckedContinuation<Result<VoiceAnswer, SpeechFailure>, Never>
        var isCancelled = false
        var deadline: Task<Void, Never>?
    }

    private static let mostFailures = 3
    /// In seconds. Nothing we have said takes so long.
    private static let longest = 60.0

    private let program: URL
    private let arguments: [String]
    private let patience: Patience
    private var running: RunningVoice?
    /// When it last said something: from then on it rests.
    private var heard = ContinuousClock.now
    private var waiting: Waiting?
    /// In a row: since something was last said to its end.
    private var failures = 0

    /// `program` is `notch-voice` by its full path, `model` the file it speaks with and `digest` the SHA-256 that has to have.
    public init(_ program: URL, model: URL, digest: String) {
        self.init(program, [model.path(percentEncoded: false), digest], patience: Patience())
    }

    init(_ program: URL, _ arguments: [String], patience: Patience) {
        self.program = program
        self.arguments = arguments
        self.patience = patience
    }

    public func prepare(_ text: String) async throws(SpeechFailure) -> Prepared {
        guard failures < Self.mostFailures else { throw .unusable }
        guard waiting == nil else { throw .busy }
        if running != nil, heard.duration(to: .now) >= patience.resting { letGo() }
        guard let voice = running ?? start() else {
            failures += 1
            throw .breakdown
        }
        let id = UUID()
        guard case .ready(_, let seconds) = try await ask(.prepare(id: id, text: text), id, .preparing, of: voice, within: patience.preparing) else { throw .breakdown }
        return Prepared(id: id, length: .seconds(seconds))
    }

    public func play(_ prepared: Prepared) async throws(SpeechFailure) {
        guard waiting == nil else { throw .busy }
        guard let running else { throw .gone }
        _ = try await ask(.play(id: prepared.id), prepared.id, .playing, of: running, within: prepared.length + patience.beyondTheSound)
        failures = 0
    }

    public func reset() {
        failures = 0
        letGo()
        finish(.failure(.cancelled))
    }

    private func start() -> RunningVoice? {
        guard let voice = RunningVoice(program, arguments) else { return nil }
        running = voice
        Task { [weak self, answers = voice.answers, id = voice.id] in
            for await answer in answers { await self?.hear(answer, from: id) }
            await self?.hasEnded(id)
        }
        return voice
    }

    private func ask(
        _ request: VoiceRequest, _ id: UUID, _ step: Waiting.Step, of voice: RunningVoice, within limit: Duration
    ) async throws(SpeechFailure) -> VoiceAnswer {
        guard !Task.isCancelled else { throw .cancelled }
        let result = await withTaskCancellationHandler {
            await withCheckedContinuation { answer in
                waiting = Waiting(id: id, step: step, answer: answer)
                wait(limit)
                if !voice.say(request) { breakDown() }
            }
        } onCancel: {
            Task { await self.cancel(id) }
        }
        return try result.get()
    }

    /// From now on there is so much time left for an answer.
    private func wait(_ limit: Duration) {
        guard let id = waiting?.id else { return }
        waiting?.deadline?.cancel()
        waiting?.deadline = Task { [weak self] in
            guard (try? await Task.sleep(for: limit)) != nil else { return }
            await self?.isLate(id)
        }
    }

    private func isLate(_ id: UUID) { if waiting?.id == id { breakDown() } }

    private func cancel(_ id: UUID) {
        guard waiting?.id == id else { return }
        waiting?.isCancelled = true
        wait(patience.cancelling)
        if running?.say(.cancel(id: id)) != true { breakDown() }
    }

    private func hear(_ answer: VoiceAnswer, from voice: UUID) {
        guard isRunning(voice) else { return }
        heard = .now
        guard let waiting, waiting.id == answer.id else { return breakDown() } // we have asked nothing of the kind
        switch (answer, waiting.step) {
        case (.ready, .preparing) where waiting.isCancelled: break // on its way before it heard of that, which it will answer too
        case (.ready(_, let seconds), .preparing) where (0...Self.longest).contains(seconds): finish(.success(answer))
        case (.finished, .playing): finish(.success(answer))
        case (.cancelled, _) where waiting.isCancelled: finish(.failure(.cancelled))
        case (.failed(_, .engine), _): breakDown()
        case (.failed(_, let why), _): finish(.failure(SpeechFailure(why)))
        default: breakDown()
        }
    }

    private func hasEnded(_ voice: UUID) {
        guard isRunning(voice) else { return }
        if waiting == nil { running = nil } else { breakDown() }
    }

    private func isRunning(_ voice: UUID) -> Bool { running?.id == voice }

    /// It is not asked again: a new one is started for the next sentence.
    private func breakDown() {
        failures += 1
        letGo()
        finish(.failure(waiting?.isCancelled == true ? .cancelled : .breakdown))
    }

    private func letGo() {
        running?.leave()
        running = nil
    }

    private func finish(_ result: Result<VoiceAnswer, SpeechFailure>) {
        waiting?.deadline?.cancel()
        waiting?.answer.resume(returning: result)
        waiting = nil
    }
}

private extension SpeechFailure {
    init(_ fault: VoiceFault) {
        self = switch fault {
        case .busy: .busy
        case .text: .text
        case .gone: .gone
        case .modelMissing: .model(.missing)
        case .modelDamaged: .model(.damaged)
        case .output: .output
        case .engine: .breakdown
        }
    }
}
