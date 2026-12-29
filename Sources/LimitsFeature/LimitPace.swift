import Foundation
import Limits

/// When the agents are worth asking again.
struct LimitPace {
    /// Figures younger than this are not asked for again.
    static let fresh: TimeInterval = 5 * 60
    /// The same where nobody could tell any, as before the network is there.
    static let retry: TimeInterval = 30

    private var asked: Date?
    private var isUnanswered = false

    mutating func begin(at now: Date) { (asked, isUnanswered) = (now, false) }
    mutating func end(with answers: [LimitAnswer]) { isUnanswered = !answers.isEmpty && answers.allSatisfy { $0 == .silent } }

    func isDue(at now: Date, _ ledger: LimitLedger) -> Bool {
        guard let asked else { return true }
        // An asking that lies ahead is the work of a clock that was set back.
        return !(0..<(isUnanswered ? Self.retry : Self.fresh)).contains(now.timeIntervalSince(asked)) || ledger.hasReset(since: asked, by: now)
    }

    /// Until whoever goes on looking wants new figures. One second more: a wait that ended early would only be followed by another.
    func rest(at now: Date) -> TimeInterval {
        min(max(Self.fresh - (asked.map { now.timeIntervalSince($0) } ?? 0), 0), Self.fresh) + 1
    }
}
