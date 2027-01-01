import SpokenWords

/// Something that is so now and that may be said aloud.
public struct Telling: Identifiable, Sendable {
    /// The same for as long as it is the same thing.
    public let id: String
    public let spoken: Spoken
    /// What matters more is said first.
    let weight: Int
    /// The hub has opened by itself for it. It is said at once: nobody has to find out first whether it lasts.
    let isCard: Bool

    public static func happening(_ id: String, _ spoken: Spoken, weight: Int) -> Telling { Telling(id: id, spoken: spoken, weight: weight, isCard: false) }
    public static func card(_ id: String, _ spoken: Spoken) -> Telling { Telling(id: id, spoken: spoken, weight: .max, isCard: true) }
}
