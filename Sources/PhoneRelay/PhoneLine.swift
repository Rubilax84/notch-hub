import Foundation
import PhoneWords

/// A link that nobody has taken yet.
public struct PhoneOffer: Equatable, Sendable {
    public let secret: PhoneSecret
    /// Whoever opens it first and presses Start gets the notices.
    public let address: URL

    public init(secret: PhoneSecret, address: URL) { (self.secret, self.address) = (secret, address) }
}

public enum PhoneState: Equatable, Sendable {
    case waiting
    /// The first name of whoever has taken the link, as Telegram has it. Anything may be in it, and the relay forgets it soon.
    case connected(name: String?)
}

public enum PhoneFailure: Error, Equatable, Sendable {
    /// The relay knows no such link, or nobody has taken it.
    case notLinked
    /// The chat has blocked the bot, and the link is deleted.
    case blocked
    /// Less than 10 s after the last one.
    case soon
    /// No more for this Mac today.
    case day
    /// Too many for the relay: messages of all together, or new links.
    case busy
    /// No answer, or none in time. Nobody knows whether anything came of it.
    case unreachable
    /// An answer that is a failure, or one that nobody here understands.
    case refused
}

/// The way to the relay. Whatever fails is not tried again: a message may be lost, but is never sent twice.
public protocol PhoneLine: Sendable {
    func offer() async throws(PhoneFailure) -> PhoneOffer
    func state(of secret: PhoneSecret) async throws(PhoneFailure) -> PhoneState
    /// Also right when there was none.
    func remove(_ secret: PhoneSecret) async throws(PhoneFailure)
    /// Over once Telegram has taken it. Whether it is delivered nobody tells.
    func send(_ fact: PhoneFact, more: Int, by secret: PhoneSecret) async throws(PhoneFailure)
}
