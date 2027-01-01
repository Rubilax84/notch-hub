import Foundation
import Limits
import NotchShell
import Observation
import SwiftUI

/// The limits as the screen shows them. It asks when the hub is opened and while they are looked at, and never while it is closed.
@MainActor @Observable
public final class LimitsStore {
    enum Phase { case unasked, asking, answered }

    private(set) var lines: [LimitLine] = []
    /// All that each of the owners has told, where a line has only the fullest.
    private(set) var windows: [LimitOwner: [LimitWindow]] = [:]
    /// Those that were asked last and could not tell, and of whom no earlier figure is left. Beside the others they would seem to be forgotten.
    private(set) var mute: [LimitOwner] = []
    private(set) var phase = Phase.unasked
    /// There is an agent on this Mac that somebody works with and that can be asked.
    private(set) var hasSource = false
    /// All have answered, and none of them has a limit.
    private(set) var isUnlimited = false
    /// Whether there is anything to say of limits here. That the figures could not be had is worth saying.
    var isShown: Bool { !lines.isEmpty || hasSource && !isUnlimited }
    /// For the closed notch.
    var warning: LimitWarning? { warnings.front }
    var unseen: [LimitWarning] { warnings.unseen }

    /// An agent with more than one login, so that its name does not tell whose limits are meant.
    func hasSeveral(of agent: String) -> Bool { (lines.map(\.owner) + mute).count { $0.agent == agent } > 1 }

    /// When an owner can go on whose allowance for all models is used up, as far as it was told. One for a few models stops nobody who uses another.
    public func end(ofUsedUp owner: LimitOwner) -> Date? {
        (windows[owner] ?? []).filter { $0.models == nil && $0.percent == 100 }.compactMap(\.resets).max()
    }

    @ObservationIgnored private let survey: LimitSurvey
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let wait: @Sendable (TimeInterval) async throws -> Void
    @ObservationIgnored private let onChange: () -> Void
    @ObservationIgnored private var silent: Set<LimitOwner> = []
    @ObservationIgnored private var ledger = LimitLedger()
    @ObservationIgnored private var pace = LimitPace()
    @ObservationIgnored private var warnings = LimitWarnings()
    @ObservationIgnored private var requests: AsyncStream<Void>.Continuation?
    /// Waits for the moments at which figures pass away. One wait for each, and none when there are no figures.
    @ObservationIgnored private var passing: Task<Void, Never>?

    /// `wait` lets seconds pass. The time in which the Mac sleeps counts, so that what is due then is made up for on waking.
    public init(
        survey: LimitSurvey, now: @escaping () -> Date = { .now },
        wait: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0), clock: .continuous) },
        onChange: @escaping () -> Void
    ) {
        self.survey = survey
        self.now = now
        self.wait = wait
        self.onChange = onChange
    }

    /// The hub was opened, whether the figures are in it or not. What is requested during an asking is answered by it.
    func request() { requests?.yield() }

    /// Somebody looks at the figures, until this is cancelled.
    func watch() async {
        repeat { request() } while (try? await wait(pace.rest(at: now()))) != nil
    }

    /// The hub was open with them.
    func markSeen() {
        warnings.markSeen()
        onChange()
    }

    /// Works until it is cancelled; an asking under way ends with it, and its programs too.
    public func follow() async {
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        requests = continuation
        hasSource = await !survey.questions().isEmpty
        show()
        for await _ in stream where pace.isDue(at: now(), ledger) { await ask() }
        passing?.cancel()
    }

    private func ask() async {
        pace.begin(at: now())
        phase = .asking
        show()
        let questions = await survey.questions()
        hasSource = !questions.isEmpty
        var answers: [LimitAnswer] = []
        silent.formIntersection(questions.map(\.owner))
        await survey.ask(questions) { owner, answer in
            answers.append(answer)
            if answer != .silent { silent.remove(owner) } else if !Task.isCancelled { silent.insert(owner) }
            ledger.hear(answer.readings, at: now())
            show()
        }
        phase = .answered
        if Task.isCancelled {
            pace = LimitPace() // it was not answered
        } else {
            pace.end(with: answers)
            isUnlimited = !answers.isEmpty && answers.allSatisfy { $0 == .told([]) }
        }
        show()
    }

    /// Shows what the ledger says now, and again whenever it will say something else by itself.
    private func show() {
        refresh()
        passing?.cancel()
        passing = Task { [weak self, wait] in
            while let time = self?.timeToNextChange, (try? await wait(time)) != nil { self?.refresh() }
        }
    }

    private func refresh() {
        let now = now(), latest = ledger.lines(at: now)
        withAnimation(Motion.change) {
            lines = latest
            mute = silent.subtracting(latest.map(\.owner)).sorted { ($0.agent, $0.profile ?? "") < ($1.agent, $1.profile ?? "") }
            windows = Dictionary(uniqueKeysWithValues: latest.map { ($0.owner, ledger.windows(of: $0.owner, at: now)) })
        }
        warnings.settle(latest.flatMap { line in (windows[line.owner] ?? []).map { LimitWarning(owner: line.owner, window: $0) } })
        onChange()
    }

    /// `nil` when there is nothing that could pass. One second more, since a wait that ended early would only be followed by another.
    private var timeToNextChange: TimeInterval? {
        let now = now()
        return ledger.nextChange(after: now).map { $0.timeIntervalSince(now) + 1 }
    }
}
