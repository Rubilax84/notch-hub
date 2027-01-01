import SpokenWords

/// The name of a project, if it may stand in a message on the phone: one that may be said aloud, with at most 4 digits altogether, for a phone may
/// make a number of more that can be tapped. The relay holds it to the same rule once more: relay/src/projectName.ts.
public struct PhoneName: Equatable, Sendable {
    static let mostDigits = 4

    public let words: String

    init?(_ name: String) { self.init(SpokenName(name)) }

    /// What is worked on in a folder, by its name.
    init?(projectIn folder: String) { self.init(SpokenName(projectIn: folder)) }

    private init?(_ name: SpokenName?) {
        guard let words = name?.words, words.count(where: \.isNumber) <= Self.mostDigits else { return nil }
        self.words = words
    }
}
