import Foundation
import VoiceTalk

/// Takes what the hub says and answers it. There is one sentence at a time, from the first word about it to the last, and when there was nothing
/// to do for a while the program ends.
actor Desk {
    private enum Stage {
        case making(Task<Void, Never>)
        case ready(Sound)
        case playing(Task<Void, Never>)
    }

    private let maker: any SoundMaker
    private let player: any SoundPlayer
    private let clock: any Clock<Duration>
    private let rest: Duration
    private let say: @Sendable (VoiceAnswer) -> Void
    private let end: @Sendable () -> Void

    private var current: (id: UUID, stage: Stage)?
    private var resting: Task<Void, Never>?

    /// `end` is called after a time of `rest` with nothing being made or said. One that is ready and not asked for does not keep the program.
    init(
        maker: any SoundMaker, player: any SoundPlayer, clock: any Clock<Duration> = ContinuousClock(), rest: Duration = VoiceRest.time,
        say: @escaping @Sendable (VoiceAnswer) -> Void, end: @escaping @Sendable () -> Void
    ) {
        self.maker = maker
        self.player = player
        self.clock = clock
        self.rest = rest
        self.say = say
        self.end = end
    }

    /// To be called at the start too: somebody may start the program and say nothing.
    func beginRest() {
        resting?.cancel()
        resting = Task { [clock, rest, end] in
            guard (try? await clock.sleep(for: rest)) != nil, !Task.isCancelled else { return } // a word may have come just as it was over
            end()
        }
    }

    /// Before the end of the program: a word that is half said fades first.
    func leave() async {
        guard case .playing(let task) = current?.stage else { return }
        task.cancel()
        await task.value
    }

    func take(_ request: VoiceRequest) {
        switch request {
        case .prepare(let id, let text): prepare(id, text)
        case .play(let id): play(id)
        case .cancel(let id): cancel(id)
        }
    }

    private func prepare(_ id: UUID, _ text: String) {
        switch current?.stage {
        case .making, .playing: return say(.failed(id: id, why: .busy))
        case .ready, nil: break // that one was not wanted
        }
        resting?.cancel()
        current = (id, .making(Task { [maker] in
            do throws(VoiceFault) {
                made(id, try await maker.sound(of: text))
            } catch {
                close(id, .failed(id: id, why: error))
            }
        }))
    }

    private func made(_ id: UUID, _ sound: Sound) {
        guard current?.id == id else { return } // cancelled meanwhile
        current = (id, .ready(sound))
        say(.ready(id: id, seconds: sound.seconds))
        beginRest()
    }

    private func play(_ id: UUID) {
        guard let current, current.id == id, case .ready(let sound) = current.stage else { return say(.failed(id: id, why: .gone)) }
        resting?.cancel()
        self.current = (id, .playing(Task { [player] in
            do throws(VoiceFault) {
                try await player.play(sound)
                close(id, Task.isCancelled ? .cancelled(id: id) : .finished(id: id))
            } catch {
                close(id, .failed(id: id, why: error))
            }
        }))
    }

    private func cancel(_ id: UUID) {
        guard let current, current.id == id else { return } // it was over before the word came, and that has been said
        switch current.stage {
        case .making(let task):
            task.cancel()
            close(id, .cancelled(id: id))
        case .ready: close(id, .cancelled(id: id))
        case .playing(let task): task.cancel() // and is answered once it is silent
        }
    }

    private func close(_ id: UUID, _ answer: VoiceAnswer) {
        guard current?.id == id else { return }
        current = nil
        say(answer)
        beginRest()
    }
}
