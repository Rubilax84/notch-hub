import Observation
import Speech
import SpokenWords

/// Says aloud what has come to be so, if it still is when it can be said and nothing asks for quiet. While there is nothing to say it does nothing:
/// no timer runs and nobody is asked.
@MainActor @Observable
public final class Announcer {
    /// What the user wants to hear of.
    public struct Choices: Equatable, Sendable {
        public var topics: Set<Spoken.Topic>
        public var saysNames: Bool
        public init(topics: Set<Spoken.Topic>, saysNames: Bool) { (self.topics, self.saysNames) = (topics, saysNames) }
    }

    /// A clock that goes on while the Mac sleeps: what was to be said before is old afterwards.
    public struct Time {
        let now: () -> ContinuousClock.Instant
        let sleep: @Sendable (ContinuousClock.Instant) async -> Void

        public init(now: @escaping () -> ContinuousClock.Instant = { .now }, sleep: @escaping @Sendable (ContinuousClock.Instant) async -> Void = { try? await Task.sleep(until: $0, clock: .continuous) }) {
            (self.now, self.sleep) = (now, sleep)
        }
    }

    private struct Saying {
        let items: [Agenda.Item]
        let task: Task<Void, Never>
        /// It cannot be heard yet.
        var isBeingMade = true
        /// It takes a moment until it has ended, and what comes meanwhile is not for it any more.
        private(set) var isCalledOff = false

        init(items: [Agenda.Item], task: Task<Void, Never>) { (self.items, self.task) = (items, task) }

        mutating func callOff() {
            isCalledOff = true
            task.cancel()
        }
    }

    /// Why the last sentence was not said, until one is. After some nothing is tried any more until `tryAgain`.
    public private(set) var trouble: SpeechFailure?
    /// An example was asked for, and is not over.
    public private(set) var isSayingExample = false

    @ObservationIgnored private let voice: any Speaking
    @ObservationIgnored private let surroundings: any QuietSource
    @ObservationIgnored private let choices: () -> Choices
    @ObservationIgnored private let time: Time
    @ObservationIgnored private var agenda = Agenda()
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var rest: Task<Void, Never>?
    @ObservationIgnored private var saying: Saying?

    /// Nothing is being said, and nothing waits to be: no timer runs.
    public var isResting: Bool { work == nil }

    public init(_ voice: any Speaking, _ surroundings: any QuietSource, time: Time = Time(), choices: @escaping () -> Choices) {
        (self.voice, self.surroundings, self.time, self.choices) = (voice, surroundings, time, choices)
    }

    /// `new` has just come to be so, and `all` is all that is so now, cards too. `isSeen`: the user has the hub open and sees it there.
    public func hear(_ new: [Telling], of all: [Telling], isSeen: Bool) {
        let topics = choices().topics, isDeaf = isSeen || trouble?.lasts == true
        for telling in agenda.hear(new, of: all, at: time.now(), isWanted: { !isDeaf && topics.contains($0) }) { telling.spoken.gather() }
        if let saying, !saying.isCalledOff {
            let isOver = !saying.items.isEmpty && !saying.items.contains(where: agenda.isSo), hasCard = saying.items.contains(where: \.telling.isCard)
            if isOver, saying.isBeingMade || hasCard {
                self.saying?.callOff()
            } else if !isOver, saying.isBeingMade, !hasCard, agenda.hasCard {
                // The card tells more, and somebody waits. The rest is said with it.
                agenda.putBack(saying.items)
                self.saying?.callOff()
            }
        }
        wake()
    }

    /// The user has clicked in the open hub.
    public func clicked() { agenda.click(at: time.now()) }

    /// Nothing that was to be said is, and what is being said ends.
    public func hush() {
        agenda.clear()
        saying?.callOff()
        rest?.cancel()
    }

    /// Says an example, also where it is a time to be quiet, but not into a call.
    public func sayExample() {
        guard !isSayingExample else { return }
        hush()
        isSayingExample = true
        wake()
    }

    public func tryAgain() async {
        hush()
        await voice.reset()
        trouble = nil
    }

    /// Lets go of whatever it holds.
    public func end() async {
        hush()
        isSayingExample = false
        await voice.reset()
    }

    /// One thing after the other, and over when there is nothing left.
    private func wake() {
        rest?.cancel()
        if work == nil { work = Task { await run() } }
    }

    private func run() async {
        while true {
            if isSayingExample {
                await say([]) { await self.attemptExample() }
                isSayingExample = false
                continue
            }
            switch agenda.next(at: time.now()) {
            case .say(let items): await say(items) { await self.attempt(items) }
            case .wait(let moment):
                let rest = Task { [time] in await time.sleep(moment) }
                self.rest = rest
                await rest.value
            case nil:
                work = nil
                return
            }
        }
    }

    private func say(_ items: [Agenda.Item], _ attempt: @escaping @MainActor () async -> Void) async {
        let task = Task { await attempt() }
        saying = Saying(items: items, task: task)
        await task.value
        saying = nil
    }

    private func attempt(_ items: [Agenda.Item]) async {
        guard await surroundings.quiet().reason == nil, !Task.isCancelled else { return }
        let saysNames = choices().saysNames
        let all = items.compactMap { item in item.telling.spoken.phrase().map { (item: item, phrase: $0) } }
        guard let text = Utterance.text(all.map { ($0.phrase, $0.item.telling.spoken.crowd) }, withNames: saysNames) else { return }
        do throws(SpeechFailure) {
            let prepared = try await voice.prepare(text)
            let quiet = await surroundings.quiet()
            guard !Task.isCancelled, quiet.reason == nil else { return }
            let now = time.now(), choices = choices()
            let left = all.map(\.item).filter { agenda.isStill($0, at: now) && choices.topics.contains($0.telling.spoken.topic) }
            guard left.count == all.count, choices.saysNames == saysNames else { return agenda.putBack(left) } // another sentence has to be made
            saying?.isBeingMade = false
            agenda.began(left, at: now)
            defer { agenda.ended(at: time.now()) }
            try await voice.play(prepared)
            trouble = nil
        } catch { fail(error) }
    }

    private func attemptExample() async {
        guard await !surroundings.isInCall(), !Task.isCancelled else { return }
        do throws(SpeechFailure) {
            let prepared = try await voice.prepare(Utterance.example)
            guard await !surroundings.isInCall(), !Task.isCancelled else { return }
            defer { agenda.ended(at: time.now()) }
            try await voice.play(prepared)
            trouble = nil
        } catch { fail(error) }
    }

    private func fail(_ failure: SpeechFailure) {
        switch failure {
        case .cancelled, .busy, .text, .gone: return // of this one sentence, and nothing to tell of
        case .output, .breakdown: trouble = failure
        case .model, .unusable:
            trouble = failure
            agenda.clear()
        }
    }
}

extension SpeechFailure {
    /// Nothing more is tried until somebody does something about it.
    public var lasts: Bool {
        switch self {
        case .model, .unusable: true
        case .cancelled, .busy, .text, .gone, .output, .breakdown: false
        }
    }
}
