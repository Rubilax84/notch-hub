import Announcing
import NotchShell
import Observation
import Speech
import VoiceModel

/// Turns the voice on and off, and knows how it stands with it. While it is off nobody tells it anything, and nothing of it runs.
@MainActor @Observable
final class VoiceDesk {
    let choices: VoiceChoices
    /// `nil` until somebody wants to know.
    private(set) var model: ModelState?
    /// As it was when the user last looked.
    private(set) var silence: Quiet.Reason?
    /// The voice is on and has all it needs.
    private(set) var isSpeaking = false

    @ObservationIgnored private let announcer: Announcer
    @ObservationIgnored private let audience: VoiceAudience
    @ObservationIgnored private let keeper: any ModelKeeping
    @ObservationIgnored private let room: VoiceRoom
    /// Has the hub tell somebody of all that happens, or nobody.
    @ObservationIgnored private var listen: ((any HubAudience)?) -> Void = { _ in }
    @ObservationIgnored private var following: Task<Void, Never>?
    @ObservationIgnored private var minding: Task<Void, Never>?

    init(_ choices: VoiceChoices, _ voice: any Speaking, _ keeper: any ModelKeeping, _ room: VoiceRoom, time: Announcer.Time = .init()) {
        (self.choices, self.keeper, self.room) = (choices, keeper, room)
        announcer = Announcer(voice, room, time: time) { choices.announced }
        audience = VoiceAudience(announcer)
    }

    var trouble: SpeechFailure? { announcer.trouble }
    var isSayingExample: Bool { announcer.isSayingExample }
    var isResting: Bool { announcer.isResting }

    /// From now on it speaks of the hub, if it is on.
    func start(_ hub: some HubToHear) {
        room.isLookedAt = { [weak hub] in hub?.isLookedAt == true }
        listen = { [weak hub] in hub?.audience = $0 }
        if choices.isOn { follow() }
    }

    // MARK: What the settings and the menu do

    /// The user looks at the settings: how does it stand now?
    func look() async {
        follow()
        guard isSpeaking else { return }
        let reason = await room.quiet().reason
        silence = isSpeaking ? reason : nil
    }

    func turn(on: Bool) {
        choices.isOn = on
        if on { follow() } else if case .fetching = model { Task { await keeper.cancel() } }
        settle()
    }

    func mute(_ isMuted: Bool) {
        choices.isMuted = isMuted
        if isMuted { announcer.hush() }
        Task { await look() }
    }

    func fetch() { Task { await keeper.fetch() } }
    func cancelFetch() { Task { await keeper.cancel() } }

    /// Where it may not be said, the settings tell why.
    func sayExample() {
        announcer.sayExample()
        Task { await look() }
    }

    func tryAgain() {
        Task {
            await announcer.tryAgain()
            await look()
        }
    }

    func remove() {
        turn(on: false)
        Task {
            await announcer.end() // it has the file open
            await keeper.remove()
        }
    }

    // MARK: How it stands

    private func follow() {
        guard following == nil else { return }
        following = Task { [weak self, keeper] in
            for await state in await keeper.states() {
                guard let self else { return }
                model = state
                settle()
            }
        }
    }

    private func settle() {
        let speaks = choices.isOn && model == .ready
        guard speaks != isSpeaking else { return }
        isSpeaking = speaks
        if speaks {
            room.start { [announcer] in announcer.hush() }
            listen(audience)
            minding = Task { [announcer, keeper] in
                await announcer.tryAgain() // with what went wrong before this has nothing to do
                for await trouble in Observations({ announcer.trouble }) { if case .model = trouble { await keeper.check() } }
            }
            Task { await look() }
        } else {
            listen(nil)
            room.stop()
            minding?.cancel()
            silence = nil
            Task { await announcer.end() }
        }
    }
}

/// The hub as the voice needs it.
@MainActor
protocol HubToHear: AnyObject {
    var audience: (any HubAudience)? { get set }
    var isLookedAt: Bool { get }
}

extension NotchShell: HubToHear {}
