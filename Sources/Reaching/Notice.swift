import PhoneWords

/// Something that is so now and may be told on the phone.
public struct Notice: Equatable, Sendable {
    /// Whom it is about. A card of a session and the word of the list that it waits are about one.
    public let about: String
    public let fact: PhoneFact
    /// The hub has opened for it by itself. Else it stands in the list.
    public let isCard: Bool

    public init(about: String, _ fact: PhoneFact, isCard: Bool = false) { (self.about, self.fact, self.isCard) = (about, fact, isCard) }

    var hasFailed: Bool { if case .failed = fact.matter { true } else { false } }
}
