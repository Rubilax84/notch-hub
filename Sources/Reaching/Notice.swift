import PhoneWords

/// Something that is so now and may be told on the phone.
public struct Notice: Equatable, Sendable {
    /// Whom it is about. A card of a session and the word of the list that it waits are about one.
    public let about: String
    public let fact: PhoneFact
    /// When it came to be so, in seconds since 1970. `nil` where nobody tells, as of a card.
    public let began: Double?
    /// The hub has opened for it by itself. Else it stands in the list.
    public let isCard: Bool

    public init(about: String, _ fact: PhoneFact, began: Double? = nil, isCard: Bool = false) { (self.about, self.fact, self.began, self.isCard) = (about, fact, began, isCard) }

    var hasFailed: Bool { if case .failed = fact.matter { true } else { false } }
}
