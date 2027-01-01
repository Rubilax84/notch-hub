import CryptoKit
import Foundation

/// Decides which of the things that are told have only just happened. The same told again is none: after a refresh, a lost connection,
/// a sleep of the Mac or a new start of the app.
public struct Novelty {
    public typealias Instant = SuspendingClock.Instant

    /// What has just come to be so.
    struct News {
        /// In the order it was told in.
        let all: [Happening]
        /// It came while the hub was open.
        let isSeen: Bool
        /// The most important of it, or `nil` where the user need not be shown that it is there.
        var toShow: Happening? { isSeen ? nil : all.foremost }
    }

    /// Told again within this time after it was gone, it is the same. By a clock that stands still while the Mac sleeps.
    static let remembers = Duration.seconds(600)
    /// In seconds. The clock of a server is read anew with each connection, so what was gone with the last one comes back with a time that is a little
    /// other. Less than one, for some count instead of telling the time.
    static let wobble = 0.5

    private struct Known {
        var time: Happening.Time?
        /// `nil` while it is told.
        var gone: Instant?
        /// From before the start, when only that it was so was kept.
        var isOfLastRun = false

        func isSame(_ time: Happening.Time?) -> Bool {
            if isOfLastRun || self.time == time { return true }
            switch (self.time, time) {
            case (_, .moved): return gone == nil
            case (.began(let before), .began(let now)): return gone != nil && abs(now - before) < Novelty.wobble
            default: return false
            }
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

    /// What is new in all that is told now. From then on it is known, seen or not.
    mutating func take(_ all: [Happening], isSeen: Bool, at now: Instant = .now) -> News {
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
        return News(all: new, isSeen: isSeen)
    }

    /// What is kept on disk says nothing of projects or sessions.
    private static func mark(_ what: String) -> String { SHA256.hash(data: Data(what.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined() }
}
