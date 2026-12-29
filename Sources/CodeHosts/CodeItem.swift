import Foundation

/// A request to take changes in, or a branch that is built without one.
public struct CodeItem: Identifiable, Equatable, Sendable {
    /// The same from every login that sees it.
    public struct ID: Hashable, Sendable {
        /// As people call it.
        public let host: String
        public let project: String
        /// "#12" or "!12" for a request, the name of a branch.
        public let name: String

        public init(host: String, project: String, name: String) {
            self.host = host
            self.project = project
            self.name = name
        }
    }

    public let id: ID
    /// A request's title, the name of a branch.
    public let title: String
    public let link: CodeLink?
    /// The last one. What is told of a build is told once for each.
    public let commit: String
    public let changed: Date
    public let build: CodeBuild?
    /// `nil` for a branch.
    public let request: CodeRequest?

    /// `title` may come from anyone: what is not to be seen in it, or turns the text around, is left out.
    public init(id: ID, title: String, link: CodeLink?, commit: String, changed: Date, build: CodeBuild?, request: CodeRequest?) {
        self.id = id
        self.title = Self.plain(title)
        self.link = link
        self.commit = commit
        self.changed = changed
        self.build = build
        self.request = request
    }

    private static func plain(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.filter { scalar in
            scalar.properties.generalCategory != .control && !scalar.properties.isBidiControl
        }))
    }
}

public struct CodeRequest: Equatable, Sendable {
    public enum Role: Sendable { case author, reviewer }

    /// What the host says of taking it in.
    public enum Standing: Sendable {
        case conflict, changesRequested
        /// Nothing is in its way.
        case ready
        /// Somebody has still to approve it.
        case inReview
        /// Something else is still to be done.
        case open
        /// The host does not know yet, or says what we do not understand.
        case unknown
    }

    public let role: Role
    public let isDraft: Bool
    public let standing: Standing
    /// Somebody has asked for changes, also where `standing` names a conflict.
    public let asksForChanges: Bool
    /// Whether there is a conflict is known, be it that there is none.
    public let knowsConflict: Bool
    /// When the review was asked of a reviewer, and of an author the changes. `nil` where the host does not tell.
    public let since: Date?

    public init(role: Role, isDraft: Bool, standing: Standing, asksForChanges: Bool = false, knowsConflict: Bool = true, since: Date? = nil) {
        self.role = role
        self.isDraft = isDraft
        self.standing = standing
        self.asksForChanges = asksForChanges || standing == .changesRequested
        self.knowsConflict = knowsConflict && standing != .unknown
        self.since = since
    }
}

public struct CodeBuild: Equatable, Sendable {
    public enum State: Sendable {
        case passed, failed, running
        /// It ended without a result.
        case stopped
        /// It was not to run at all.
        case skipped
        /// It goes on once somebody starts its next job by hand.
        case manual
        case unknown
    }

    /// One that has not ended by then never will.
    static let longest: TimeInterval = 2 * 60 * 60

    private let told: State
    /// When it last moved.
    public let since: Date
    private let isCertain: Bool

    /// `isCertain`: the host has told that moment. Otherwise it is only the earliest there can be.
    public init(_ state: State, since: Date, isCertain: Bool = true) {
        told = state
        self.since = since
        self.isCertain = isCertain
    }

    /// When it came to stand still as it does, `nil` where that is not known. One that runs moves as well, and that is not its beginning.
    var ended: Date? { isCertain && ![.running, .unknown].contains(told) ? since : nil }

    public func state(at now: Date) -> State { told == .running && now.timeIntervalSince(since) >= Self.longest ? .unknown : told }
}
