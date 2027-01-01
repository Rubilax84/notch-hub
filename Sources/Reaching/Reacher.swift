import Foundation
import PhoneWords
import Presence

/// Tells the phone of what is so, if it still is when it is due and nobody is at the Mac. While nobody waits it does nothing: no timer runs and the
/// Mac is not asked.
@MainActor
public final class Reacher {
    /// A clock that stands still while the Mac sleeps, and a way to have macOS keep to it.
    public struct Time {
        let now: () -> SuspendingClock.Instant
        let sleep: @Sendable (SuspendingClock.Instant) async -> Void
        /// Gives back what ends it.
        let hold: () -> () -> Void

        public init(
            now: @escaping () -> SuspendingClock.Instant = { .now }, sleep: @escaping @Sendable (SuspendingClock.Instant) async -> Void = { try? await Task.sleep(until: $0, clock: .suspending) },
            hold: @escaping () -> () -> Void = Self.keepAppNapOff
        ) {
            (self.now, self.sleep, self.hold) = (now, sleep, hold)
        }

        /// Nobody sees the app while the user is away, and macOS makes the timers of such an app late. The Mac itself may go to sleep.
        public static func keepAppNapOff() -> () -> Void {
            let activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "A notice for the phone is due")
            return { ProcessInfo.processInfo.endActivity(activity) }
        }
    }

    private let presence: any PresenceSource
    private let time: Time
    private let isWanted: (PhoneFact) -> Bool
    private let send: (PhoneFact, _ more: Int) async -> Void
    private let keep: (Told) -> Void
    private var watch: Watch { didSet { if watch.told != oldValue.told { keep(watch.told) } } }
    private var work: Task<Void, Never>?
    private var rest: Task<Void, Never>?

    /// Nothing waits to be sent: no timer runs.
    public var isResting: Bool { work == nil }

    /// `send` is over when it is known what became of it. Nothing is sent a second time. `told` is what `keep` was given last, also in the last run.
    public init(
        _ presence: any PresenceSource, time: Time = Time(), told: Told = Told(), keep: @escaping (Told) -> Void = { _ in },
        isWanted: @escaping (PhoneFact) -> Bool, send: @escaping (PhoneFact, _ more: Int) async -> Void
    ) {
        (self.presence, self.time, self.keep, self.isWanted, self.send) = (presence, time, keep, isWanted, send)
        watch = Watch(told: told.afterAStart(at: time.now()))
    }

    public func start() {
        presence.start { [weak self] in
            guard let self else { return }
            watch.lock(at: time.now()) { presence.absence().idle }
            wake()
        }
    }

    /// What was to be sent is not, and what was told is forgotten.
    public func stop() {
        presence.stop()
        watch = Watch()
        rest?.cancel()
    }

    /// `new` has just come to be so, and `all` is all that is so now.
    public func hear(new: [Notice], all: [Notice]) {
        let before = watch
        watch.hear(new: new, all: all, at: time.now()) { Watch.isAway(presence.absence()) }
        if watch != before { wake() }
    }

    /// The user wants other things told than before.
    public func chosen() { wake() }

    /// One after the other, and over when there is nothing left.
    private func wake() {
        rest?.cancel()
        if work == nil { work = Task { await run() } }
    }

    private func run() async {
        while let step = watch.next(at: time.now(), presence.absence, isWanted: isWanted) {
            switch step {
            case .send(let fact, let more):
                let release = time.hold()
                await send(fact, more)
                release()
                watch.sent(at: time.now())
            case .wait(let moment):
                let release = moment - time.now() <= Watch.patience ? time.hold() : nil
                let rest = Task { [time] in await time.sleep(moment) }
                self.rest = rest
                await rest.value
                release?()
            }
        }
        work = nil
    }
}
