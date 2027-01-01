import CryptoKit
import Foundation
import PhoneWords

/// What the phone was told, and so what it is not told again, or not yet: not after a new start of the app either, and not when a server is back whose
/// connection was lost. Kept on disk as it is, by digests from which no name can be read.
public struct Told: Codable, Equatable, Sendable {
    typealias Instant = SuspendingClock.Instant

    private struct Wait: Codable, Equatable {
        /// In seconds since 1970. `nil` while nobody tells.
        var began: Double?
        var at: Instant
        /// How many were told of with no calm between them, this one too.
        var count: Int
    }

    /// In seconds. The clock of a server is read anew with each connection, so the same moment is a little other then. Nobody is told of before half a
    /// minute is over, so another wait of the same session has not begun as soon.
    static let wobble = 10.0
    /// So many waits of one session are told of without a rest between them: they may be real questions, answered from afar by the agent's own means.
    static let atOnce = 3
    /// Of a session that goes on like that no more is told before it is over.
    static let rest = Duration.seconds(600)
    /// After it a session begins anew. Longer than the rest, or one that never stops would.
    static let calm = Duration.seconds(1800)
    /// More of each are not kept. Those go first that were told first.
    static let most = 200

    /// The last one of each session.
    private var waits: [String: Wait] = [:]
    /// Of each session and reason when it was told, until somebody was at the Mac.
    private var failures: [String: Instant] = [:]

    public init() {}

    public var isEmpty: Bool { waits.isEmpty && failures.isEmpty }
    var hasFailures: Bool { !failures.isEmpty }

    static func isSame(_ one: Double, _ other: Double) -> Bool { abs(one - other) < wobble }

    // MARK: Who waits

    func hasWait(of about: String, began: Double) -> Bool { waits[Self.mark(about)]?.began.map { Self.isSame($0, began) } ?? false }

    /// When the session may be told of again at the earliest.
    func restEnds(of about: String) -> Instant? { waits[Self.mark(about)].flatMap { $0.count < Self.atOnce ? nil : $0.at + Self.rest } }

    mutating func tell(waitOf about: String, began: Double?, at now: Instant) {
        let last = waits[Self.mark(about)], isCalm = last.map { now - $0.at >= Self.calm } ?? true
        waits[Self.mark(about)] = Wait(began: began, at: now, count: isCalm ? 1 : last!.count + 1)
        if waits.count > Self.most, let first = waits.min(by: { $0.value.at < $1.value.at })?.key { waits[first] = nil }
    }

    /// A card was told of, and the list now says since when its session waits.
    mutating func learn(_ about: String, began: Double) { waits[Self.mark(about)]?.began = began }

    // MARK: What has stopped

    func hasFailure(of about: String, _ why: PhoneFact.Why?) -> Bool { failures[Self.mark(about, why)] != nil }

    mutating func tell(failureOf about: String, _ why: PhoneFact.Why?, at now: Instant) {
        failures[Self.mark(about, why)] = now
        if failures.count > Self.most, let first = failures.min(by: { $0.value < $1.value })?.key { failures[first] = nil }
    }

    /// What was told before the last input is news again when it happens again: somebody has been at the Mac since.
    mutating func heardInput(_ idle: Duration, before now: Instant) { failures = failures.filter { now - $0.value <= idle } }

    /// The clock begins anew when the Mac is started, and then somebody has signed in. What was told is still told.
    func afterAStart(at now: Instant) -> Told {
        var told = self
        told.failures = failures.filter { $0.value <= now }
        told.waits = waits.mapValues { $0.at <= now ? $0 : Wait(began: $0.began, at: now - Self.calm, count: $0.count) }
        return told
    }

    private static func mark(_ about: String, _ why: PhoneFact.Why?) -> String { mark("\(about) \(why?.rawValue ?? "")") }
    private static func mark(_ about: String) -> String { SHA256.hash(data: Data(about.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined() }
}
