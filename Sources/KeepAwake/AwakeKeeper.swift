import Observation

/// Keeps the Mac awake as the user has chosen, for as long as `follow` runs and not a moment longer.
@MainActor @Observable
public final class AwakeKeeper {
    public private(set) var state = AwakeState.free(nil)
    public var choice: AwakeChoice {
        didSet {
            save(choice)
            settle()
        }
    }
    public var words: WorkWords { work.words }
    @ObservationIgnored private let save: (AwakeChoice) -> Void
    @ObservationIgnored private let power: any PowerSource
    @ObservationIgnored private let work: any WorkSource
    @ObservationIgnored private let blocker: any SleepBlocker
    @ObservationIgnored private let now: () -> AwakeRule.Instant
    @ObservationIgnored private let sleep: (AwakeRule.Instant) async -> Void
    @ObservationIgnored private var rule = AwakeRule()
    @ObservationIgnored private var isFollowing = false
    @ObservationIgnored private var held: (cause: AwakeState.Cause, block: any SleepBlock)?
    /// Until work that is over does not count any more.
    @ObservationIgnored private var waiting: Task<Void, Never>?

    /// `save` keeps the choice for the next start.
    public init<C: Clock>(
        _ choice: AwakeChoice, save: @escaping (AwakeChoice) -> Void, power: some PowerSource, work: some WorkSource, blocker: some SleepBlocker, clock: C = ContinuousClock()
    ) where C.Instant == ContinuousClock.Instant {
        self.choice = choice
        self.save = save
        self.power = power
        self.work = work
        self.blocker = blocker
        now = { clock.now }
        sleep = { try? await clock.sleep(until: $0, tolerance: .seconds(5)) } // nobody waits for it: macOS may do it together with other work
    }

    /// Until it is cancelled. Then the Mac may sleep, whatever is chosen: nobody would see any more what keeps it awake.
    public func follow() async {
        isFollowing = true
        defer {
            isFollowing = false
            settle()
        }
        async let power: Void = followPower()
        await work.follow { [weak self] in self?.take(work: $0) }
        await power
    }

    private func followPower() async {
        for await state in power.states() {
            rule.take(state)
            settle()
        }
    }

    private func take(work: Bool?) {
        rule.take(work: work, at: now())
        settle()
    }

    private func settle() {
        waiting?.cancel()
        waiting = nil
        var next = isFollowing ? rule.state(for: choice, at: now()) : .free(nil)
        if case .held(let cause) = next {
            // The new one is there before the old one goes.
            if held?.cause != cause { held = blocker.block(reason(cause)).map { (cause, $0) } }
            if held == nil { next = .free(.refused) }
        } else {
            held = nil
        }
        if next == .held(.work), let end = rule.end { wait(until: end) }
        if next != state { state = next }
    }

    private func wait(until end: AwakeRule.Instant) {
        waiting = Task { [weak self, sleep] in
            await sleep(end)
            if !Task.isCancelled { self?.settle() }
        }
    }

    private func reason(_ cause: AwakeState.Cause) -> String {
        switch cause {
        case .always: "Notch Hub: Keep Mac Awake is set to Always"
        case .work: "Notch Hub: \(words.presence)"
        }
    }
}
