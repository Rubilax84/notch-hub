import Foundation
import Limits

/// The book, and for each owner in it all the windows of the reading that its line was made of: a line has only the fullest of each kind.
struct LimitLedger {
    private var book = LimitBook()
    private var windows: [LimitOwner: [LimitWindow]] = [:]

    mutating func hear(_ readings: [LimitReading], at now: Date) {
        book.hear(readings, at: now)
        let lines = Dictionary(uniqueKeysWithValues: book.lines(at: now).map { ($0.owner, $0) })
        for reading in readings {
            // The book may have kept an older reading that knew more: then the windows stay with that one.
            guard let line = lines[reading.owner], Self.isMade(line, of: reading, at: now) else { continue }
            windows[reading.owner] = reading.windows
        }
        windows = windows.filter { lines[$0.key] != nil }
    }

    func lines(at now: Date) -> [LimitLine] { book.lines(at: now) }

    /// Those that have not started anew: the short ones first, and of each kind those for all models before those of a few.
    func windows(of owner: LimitOwner, at now: Date) -> [LimitWindow] {
        (windows[owner] ?? [])
            .filter { $0.resets.map { $0 > now } ?? true }
            .sorted { ($0.minutes, $0.models ?? "") < ($1.minutes, $1.models ?? "") }
    }

    func nextChange(after now: Date) -> Date? { book.nextChange(after: now) }
    func hasReset(since then: Date, by now: Date) -> Bool { book.hasReset(since: then, by: now) }

    private static func isMade(_ line: LimitLine, of reading: LimitReading, at now: Date) -> Bool {
        reading.asOf.map { min($0, now) } == line.asOf && [line.short, line.long, line.front].allSatisfy { $0.map(reading.windows.contains) ?? true }
    }
}
