import CryptoKit
import Foundation

/// Decides which of the things that are told have only just happened. The same told again is none: after a refresh, a lost connection,
/// a sleep of the Mac or a new start of the app.
public struct Novelty {
    public typealias Instant = SuspendingClock.Instant

    /// Told again within this time after it was gone, it is the same. By a clock that stands still while the Mac sleeps.
    static let remembers = Duration.seconds(600)

    private struct Known {
        var time: Happening.Time?
        /// `nil` while it is told.
        var gone: Instant?
        /// From before the start, when only that it was so was kept.
        var isOfLastRun = false

        func isSame(_ time: Happening.Time?) -> Bool {
            if isOfLastRun || self.time == time { return true }
            if gone == nil, case .moved = time { return true }
            return false
        }
    }

    private var known: [String: Known]
    private let keep: ([String]) -> Void

    /// `last` is what `keep` was given in the last run. No name can be read from it.
    public init(_ last: [String] = [], keep: @escaping ([String]) -> Void = { _ in }) { self.init(last, keep: keep, now: .now) }

    init(_ last: [String], keep: @escaping ([String]) -> Void, now: Instant) {
        known = Dictionary(last.map { ($0, Known(gone: now, isOfLastRun: true)) }) { first, _ in first }
        self.keep = keep
    }

    /// The most important of what is new in all that is told now, or `nil`. What comes while the user looks at the hub is known from then on.
    mutating func take(_ all: [Happening], isSeen: Bool, at now: Instant = .now) -> Happening? {
        let before = Set(known.keys)
        known = known.filter { $0.value.gone.map { now - $0 < Self.remembers } ?? true }
        var new: [Happening] = [], told: Set<String> = []
        for happening in all {
            let mark = Self.mark(happening.what)
            guard told.insert(mark).inserted else { continue }
            if known[mark]?.isSame(happening.time) != true { new.append(happening) }
            known[mark] = Known(time: happening.time)
        }
        for mark in known.keys where !told.contains(mark) && known[mark]!.gone == nil { known[mark]!.gone = now }
        if Set(known.keys) != before { keep(known.keys.sorted()) }
        return isSeen ? nil : new.foremost
    }

    /// What is kept on disk says nothing of projects or sessions.
    private static func mark(_ what: String) -> String { SHA256.hash(data: Data(what.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined() }
}
