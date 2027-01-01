import PhoneWords
import SpokenWords
import SwiftUI

/// Something that has come to be so and that the user may want to know of: a session waits, a build has failed, a review was asked for.
/// Told for as long as it is so and the user has neither seen nor put it away. Work that goes on is none, however far it is.
public struct Happening: Equatable, Sendable {
    /// What matters least first.
    public enum Weight: Int, Comparable, Sendable {
        /// Something is over, or there is something new.
        case news
        /// Something is about to go wrong.
        case warning
        /// Something went wrong, or it is too late.
        case failure
        /// Something waits for the user.
        case waiting

        public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

        /// The edge keeps the colour of these for as long as they last.
        var lasts: Bool { self >= .failure }
    }

    /// Which time it is that it stands so, as a date or a count.
    public enum Time: Equatable, Sendable {
        /// Another one, and it has happened again.
        case began(Double)
        /// It may still move while it stands so, as a failed build does while the rest of it ends. Another one says something only after it was otherwise.
        case moved(Double)
    }

    /// The thing and how it stands, the same for as long as it stands so.
    public var what: String
    /// `nil` where nobody tells.
    public let time: Time?
    public let weight: Weight
    /// Of the state: red, orange, yellow, green, blue or purple. A light one of these is for small words, and the edge is none.
    public let color: Color
    /// What may be said aloud of it, `nil` where nothing is.
    public var spoken: Spoken?
    /// What may be told of it on the phone, `nil` where nothing is.
    public let phone: PhoneFact?

    public init(_ what: String, time: Time? = nil, _ weight: Weight, _ color: Color, spoken: Spoken? = nil, phone: PhoneFact? = nil) {
        (self.what, self.time, self.weight, self.color, self.spoken, self.phone) = (what, time, weight, color, spoken, phone)
    }
}

extension Sequence<Happening> {
    /// The one that speaks for all: what matters most, among equals the first.
    var foremost: Happening? { reduce(nil) { best, next in best.map { next.weight > $0.weight ? next : $0 } ?? next } }
}
