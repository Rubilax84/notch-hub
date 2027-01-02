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
        /// How many were told of with no calm between them and nobody at the Mac, this one too.
        var count: Int
        /// The digest of the question it waited with, and how many were told of in a row that each asked something else. `nil` in what 0.11.1 has kept.
        var asked: String?
        var answered: Int?

        /// It asks something else than before, so somebody has answered, from afar if nobody was at the Mac.
        func isAnswered(by question: String?) -> Bool { question != nil && question != asked && (answered ?? 0) < Told.mostAnswered }

        /// Each rest is longer than the last, or a session that waits again and again all night would use up what the relay takes of this Mac in a day.
        var rest: Duration? { count < Told.atOnce ? nil : Told.rests[min(count - Told.atOnce, Told.rests.count - 1)] }
        /// Longer than the rest, or one that never stops would begin anew after each.
        var calm: Duration { max(Told.calm, (rest ?? .zero) + .seconds(1200)) }
    }

    /// In seconds. The clock of a server is read anew with each connection, so the same moment is a little other then. Nobody is told of before half a
    /// minute is over, so another wait of the same session has not begun as soon.
    static let wobble = 10.0
    /// So many waits of one session are told of without a rest between them: they may be real questions, answered from afar by the agent's own means.
    static let atOnce = 3
    /// So many questions in a row need no rest, each of them another one. Whoever talks with an agent from afar gets every one; an agent that talks with
    /// nobody does not use up the day.
    static let mostAnswered = 20
    /// Of a session that goes on like that no more is told before the first is over, then the next, and from then on the last.
    static let rests: [Duration] = [.seconds(600), .seconds(1200), .seconds(1800)]
    /// After so much at least a session begins anew.
    static let calm = Duration.seconds(1800)
    /// Of builds and reviews there is one message in so long a time.
    static let codeRests = Duration.seconds(3600)
    /// More of each are not kept. Those go first that were told first.
    static let most = 200

    /// The last one of each session.
    private var waits: [String: Wait] = [:]
    /// Of each session and reason when it was told, until somebody was at the Mac. Builds and reviews are among them.
    private var failures: [String: Instant] = [:]
    /// When there was a message of builds or reviews last, until somebody was at the Mac.
    private var code: Instant?

    public init() {}

    public var isEmpty: Bool { waits.isEmpty && failures.isEmpty && code == nil }

    static func isSame(_ one: Double, _ other: Double) -> Bool { abs(one - other) < wobble }

    // MARK: Who waits

    func hasWait(of about: String, began: Double) -> Bool { waits[Self.mark(about)]?.began.map { Self.isSame($0, began) } ?? false }

    /// When the session may be told of again at the earliest.
    func restEnds(of about: String, asking question: AskedQuestion?) -> Instant? {
        waits[Self.mark(about)].flatMap { wait in wait.isAnswered(by: Self.mark(question)) ? nil : wait.rest.map { wait.at + $0 } }
    }

    mutating func tell(waitOf about: String, asking question: AskedQuestion?, began: Double?, at now: Instant) {
        let asked = Self.mark(question)
        var wait = Wait(began: began, at: now, count: 1, asked: asked)
        if let last = waits[Self.mark(about)], now - last.at < last.calm {
            let isAnswered = last.isAnswered(by: asked)
            (wait.count, wait.answered) = (isAnswered ? 1 : last.count + 1, (last.answered ?? 0) + (isAnswered ? 1 : 0))
            wait.asked = asked ?? last.asked
        }
        waits[Self.mark(about)] = wait
        if waits.count > Self.most, let first = waits.min(by: { $0.value.at < $1.value.at })?.key { waits[first] = nil }
    }

    /// A card was told of, and the list now says since when its session waits.
    mutating func learn(_ about: String, began: Double) { waits[Self.mark(about)]?.began = began }

    // MARK: What has stopped

    /// `asked` is when a review was asked for, where that is known: another time is another one.
    func hasFailure(of about: String, _ why: PhoneFact.Why?, asked: Double? = nil) -> Bool { failures[Self.mark(about, why, asked)] != nil }

    mutating func tell(failureOf about: String, _ why: PhoneFact.Why?, asked: Double? = nil, at now: Instant) {
        failures[Self.mark(about, why, asked)] = now
        if failures.count > Self.most, let first = failures.min(by: { $0.value < $1.value })?.key { failures[first] = nil }
    }

    // MARK: Builds and reviews

    /// When there may be another message of them, if not at once.
    var codeRestEnds: Instant? { code.map { $0 + Self.codeRests } }

    mutating func tellCode(at now: Instant) { code = now }

    // MARK: Somebody was there

    /// What had stopped and was told before the last input is news again when it happens again, and neither whoever waits again nor builds and reviews need
    /// rest: somebody has been at the Mac since. The same wait is still the same.
    mutating func heardInput(_ idle: Duration, before now: Instant) {
        failures = failures.filter { now - $0.value <= idle }
        for (about, wait) in waits where now - wait.at > idle {
            waits[about]?.count = 0
            waits[about]?.answered = nil
        }
        if let code, now - code > idle { self.code = nil }
    }

    /// The clock begins anew when the Mac is started, and then somebody has signed in. What was told is still told.
    func afterAStart(at now: Instant) -> Told {
        var told = self
        told.failures = failures.filter { $0.value <= now }
        told.code = code.flatMap { $0 <= now ? $0 : nil }
        told.waits = waits.mapValues { $0.at <= now ? $0 : Wait(began: $0.began, at: now, count: 0) }
        return told
    }

    /// Without a time it is the mark that 0.11.0 has kept.
    private static func mark(_ about: String, _ why: PhoneFact.Why?, _ asked: Double?) -> String { mark("\(about) \(why?.rawValue ?? "")\(asked.map { " \($0)" } ?? "")") }
    private static func mark(_ question: AskedQuestion?) -> String? { question.map { mark($0.words) } }
    private static func mark(_ about: String) -> String { SHA256.hash(data: Data(about.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined() }
}
