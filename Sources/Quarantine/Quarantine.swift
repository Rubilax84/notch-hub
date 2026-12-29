import Foundation

/// Something an agent would have read or run, moved where none does, since it could do harm. All texts are safe to show.
public struct QuarantinedThing: Identifiable, Equatable, Sendable {
    /// What was found in it, and where.
    public struct Finding: Equatable, Sendable {
        public let file: String
        public let line: Int?
        /// What is wrong with it, in a few words.
        public let says: String
        /// What that could do to the user, in plain words, where the keeper knows.
        public let means: String?
        /// The text it was found in.
        public let text: String

        public init(file: String, line: Int?, says: String, means: String? = nil, text: String) {
            (self.file, self.line, self.says, self.means, self.text) = (file, line, says, means, text)
        }
    }

    public let id: String
    /// Another one when anything about it is another: a "yes" is to this and to nothing else.
    public let digest: String
    public let name: String
    /// The whole way to where it was.
    public let place: String
    /// Something is there again, so it cannot go back.
    public let isTaken: Bool
    public let moved: Date?
    /// How often the same was moved from there before.
    public let timesBefore: Int
    public let files: [String]
    /// What in it is no file of its own. It goes back too, and is neither read nor trusted.
    public let links: [String]
    public let findings: [Finding]

    public init(
        id: String, digest: String, name: String, place: String, isTaken: Bool = false, moved: Date? = nil, timesBefore: Int = 0,
        files: [String], links: [String] = [], findings: [Finding]
    ) {
        (self.id, self.digest, self.name, self.place, self.isTaken) = (id, digest, name, place, isTaken)
        (self.moved, self.timesBefore, self.files, self.links, self.findings) = (moved, timesBefore, files, links, findings)
    }
}

/// Something dangerous that was only told of, and why it was not moved.
public struct LeftThing: Hashable, Sendable {
    public let place: String
    public let why: String
    public init(place: String, why: String) { (self.place, self.why) = (place, why) }
}

/// Whether a thing can be put back from here.
public enum PuttingBack: Equatable, Sendable {
    case possible
    /// The user has to allow it first, with this command in a terminal.
    case needs(command: String)
    case impossible
}

public struct QuarantineShelf: Equatable, Sendable {
    public var things: [QuarantinedThing]
    public var left: [LeftThing]
    public var puttingBack: PuttingBack

    public init(things: [QuarantinedThing] = [], left: [LeftThing] = [], puttingBack: PuttingBack = .possible) {
        (self.things, self.left, self.puttingBack) = (things, left, puttingBack)
    }
}

public enum QuarantineEvent: Equatable, Sendable {
    /// Something in it is different now.
    case changed
    /// The keeper has found something and leaves it to us to tell the user.
    case notice
}

/// Whoever keeps the quarantine.
public protocol QuarantineKeeper: Sendable {
    /// Whether it is on this Mac at all. Only looks for its file.
    var isHere: Bool { get }
    /// `nil` when there is no keeper on this Mac, or none that can tell.
    func look() async -> QuarantineShelf?
    /// For one listener. The keeper can reach us only while somebody listens.
    func events() -> AsyncStream<QuarantineEvent>
    /// Puts back this very thing, as it was shown, and has it trusted. Tells whether that has happened.
    func putBack(_ thing: QuarantinedThing) async -> Bool
}
