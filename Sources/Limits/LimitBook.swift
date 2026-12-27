import Foundation

/// The freshest that was told about each owner.
public struct LimitBook: Sendable {
    /// The longest that a figure stands while nothing newer can be had: a short window is another one by then.
    static let stands: TimeInterval = 5 * 60 * 60

    private struct Entry {
        let windows: [LimitWindow]
        let asOf: Date?
        let ends: Date

        func isCurrent(at now: Date) -> Bool { ends > now && windows.contains { $0.isCurrent(at: now) } }

        /// One without an age never takes the place of one that has it.
        func isFresher(than other: Entry) -> Bool {
            guard let asOf else { return other.asOf == nil }
            return other.asOf.map { asOf >= $0 } ?? true
        }
    }

    private var entries: [LimitOwner: Entry] = [:]

    public init() {}

    public mutating func hear(_ readings: [LimitReading], at now: Date) {
        for reading in readings {
            let asOf = reading.asOf.map { min($0, now) }
            let entry = Entry(windows: reading.windows, asOf: asOf, ends: (asOf ?? now) + Self.stands)
            guard entry.isCurrent(at: now) else { continue }
            if let known = entries[reading.owner], known.isCurrent(at: now), !entry.isFresher(than: known) { continue }
            entries[reading.owner] = entry
        }
    }

    /// Those nearest to their limit first.
    public func lines(at now: Date) -> [LimitLine] {
        entries
            .filter { $0.value.isCurrent(at: now) }
            .compactMap { LimitLine(owner: $0, windows: $1.windows.filter { $0.isCurrent(at: now) }, asOf: $1.asOf) }
            .sorted {
                ($1.front.percent, $0.owner.agent, $0.owner.profile ?? "") < ($0.front.percent, $1.owner.agent, $1.owner.profile ?? "")
            }
    }

    /// When `lines` will be different without anything new being told.
    public func nextChange(after now: Date) -> Date? {
        entries.values.filter { $0.isCurrent(at: now) }.flatMap { $0.windows.compactMap(\.resets) + [$0.ends] }.filter { $0 > now }.min()
    }

    /// Something in it has started anew since, so there is more to know than was told.
    public func hasReset(since then: Date, by now: Date) -> Bool {
        entries.values.contains { $0.windows.contains { $0.resets.map { $0 > then && $0 <= now } ?? false } }
    }
}

/// One owner's allowance as it is shown.
public struct LimitLine: Identifiable, Equatable, Sendable {
    public let owner: LimitOwner
    /// The fullest of the windows that are over the same day.
    public let short: LimitWindow?
    /// The fullest of those of a week or more.
    public let long: LimitWindow?
    /// The one that is nearest to its limit, and speaks for the owner.
    public let front: LimitWindow
    public let asOf: Date?
    public var id: LimitOwner { owner }

    /// `nil` when there is no window to show.
    init?(owner: LimitOwner, windows: [LimitWindow], asOf: Date?) {
        guard let front = windows.max(by: LimitWindow.isLess) else { return nil }
        self.owner = owner
        self.front = front
        self.asOf = asOf
        short = windows.filter { !$0.isLong }.max(by: LimitWindow.isLess)
        long = windows.filter(\.isLong).max(by: LimitWindow.isLess)
    }
}
