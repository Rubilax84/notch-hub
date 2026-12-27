import Foundation
import Limits
import NotchShell
import Observation
import SwiftUI

/// The limits as the screen shows them. It asks when it is requested to, and never by itself.
@MainActor @Observable
public final class LimitsStore {
    /// Figures younger than this are not asked for again.
    static let fresh: TimeInterval = 5 * 60

    enum Phase { case unasked, asking, answered }

    private(set) var lines: [LimitLine] = []
    /// All that each of the owners has told, where a line has only the fullest.
    private(set) var windows: [LimitOwner: [LimitWindow]] = [:]
    private(set) var phase = Phase.unasked
    /// There is an agent on this Mac that can be asked.
    private(set) var hasSource = false

    @ObservationIgnored private let survey: LimitSurvey
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let wait: @Sendable (TimeInterval) async throws -> Void
    @ObservationIgnored private let onChange: () -> Void
    @ObservationIgnored private var ledger = LimitLedger()
    @ObservationIgnored private var asked: Date?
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

    /// Somebody looks at the figures. What was requested during an asking is answered by it.
    func request() { requests?.yield() }

    /// Works until it is cancelled; an asking under way ends with it, and its programs too.
    public func follow() async {
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        requests = continuation
        hasSource = await !survey.questions().isEmpty
        show()
        for await _ in stream where isDue { await ask() }
        passing?.cancel()
    }

    private var isDue: Bool {
        guard let asked else { return true }
        let now = now()
        // An asking that lies ahead is the work of a clock that was set back.
        return !(0..<Self.fresh).contains(now.timeIntervalSince(asked)) || ledger.hasReset(since: asked, by: now)
    }

    private func ask() async {
        asked = now()
        phase = .asking
        show()
        let questions = await survey.questions()
        hasSource = !questions.isEmpty
        await survey.ask(questions) { readings in
            ledger.hear(readings, at: now())
            show()
        }
        phase = .answered
        if Task.isCancelled { asked = nil } // it was not answered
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
            windows = Dictionary(uniqueKeysWithValues: latest.map { ($0.owner, ledger.windows(of: $0.owner, at: now)) })
        }
        onChange()
    }

    /// `nil` when there is nothing that could pass. One second more, since a wait that ended early would only be followed by another.
    private var timeToNextChange: TimeInterval? {
        let now = now()
        return ledger.nextChange(after: now).map { $0.timeIntervalSince(now) + 1 }
    }
}
