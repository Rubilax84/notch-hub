import Foundation

/// One thing that is said of an item. What needs the user more comes first.
public enum CodeState: CaseIterable, Sendable {
    case failed, conflict, changesRequested
    case reviewAsked
    case ready
    case running
    /// The user's own, and it is others who have to look at it.
    case inReview
    case passed, open, draft, stopped
    /// The build goes on once somebody starts its next job by hand.
    case waitsForJob
    /// A build that has told nothing. A request is at least open.
    case unknown

    /// Where it stands in the list.
    public var kind: CodeGroup.Kind {
        switch self {
        case .failed, .changesRequested, .conflict: .broken
        case .reviewAsked: .asked
        case .ready: .ready
        case .running: .running
        case .inReview, .passed, .open, .draft, .stopped, .waitsForJob, .unknown: .rest
        }
    }

    /// All that is wrong with it, or else the one thing that is to be said. Never empty.
    static func all(of item: CodeItem, at now: Date) -> [CodeState] {
        let build = item.build?.state(at: now)
        guard let request = item.request else { return [build.map(Self.init) ?? .unknown] }
        if request.role == .reviewer { return [.reviewAsked] }
        let wrong: [CodeState?] = [
            build == .failed ? .failed : nil, request.standing == .conflict ? .conflict : nil, request.asksForChanges ? .changesRequested : nil,
        ]
        let all = wrong.compactMap(\.self)
        return all.isEmpty ? [calm(request, build)] : all
    }

    /// Of the user's own request with which nothing is wrong.
    private static func calm(_ request: CodeRequest, _ build: CodeBuild.State?) -> CodeState {
        if build == .running { return .running }
        if request.isDraft { return .draft }
        // One check that never ends must not hide what else is known, but nothing is ready with it either.
        let isReady = request.standing == .ready && build != .unknown
        return switch build {
        case .stopped: .stopped
        // The host itself says whether these are in the way.
        case .skipped where !isReady: .stopped
        case .manual where !isReady: .waitsForJob
        default: request.standing == .inReview ? .inReview : isReady ? .ready : .open
        }
    }

    private init(_ build: CodeBuild.State) {
        self = switch build {
        case .passed: .passed
        case .failed: .failed
        case .running: .running
        case .stopped, .skipped: .stopped
        case .manual: .waitsForJob
        case .unknown: .unknown
        }
    }
}

/// A state of an item and its time.
public struct CodeStatus: Equatable, Sendable {
    public let state: CodeState
    /// When it began. `nil` where the host does not tell: most of them keep only the time of the last change of any kind.
    public let began: Date?
    /// Of all that is known the last: the beginning of the state, or else any change.
    public let latest: Date
    public let want: CodeWant

    init(_ item: CodeItem, _ state: CodeState) {
        self.state = state
        want = CodeWant(item, state)
        began = switch state {
        case .failed, .passed, .stopped, .waitsForJob: item.build?.ended
        case .reviewAsked, .changesRequested: item.request?.since
        case .conflict, .ready, .running, .inReview, .open, .draft, .unknown: nil
        }
        latest = began ?? (state == .running ? item.build?.since : nil) ?? item.changed
    }
}

public struct CodeRow: Identifiable, Equatable, Sendable {
    /// Somebody may keep a request open for years. After this it asks nothing of the user any more.
    static let stands: TimeInterval = 14 * 24 * 60 * 60

    public let item: CodeItem
    /// How it stands, whatever the user has put away.
    public let status: CodeStatus
    /// What is said of it where only the most urgent is told: the first that the user is not done with. The same as `status` when they are done with all of it.
    public let front: CodeStatus
    /// The user has seen all that there is to say of it, and wants to hear no more of it.
    public let isPutAway: Bool
    /// They have put away some of that, or all.
    public let hasPutAway: Bool
    /// Where it stands in the list: by what is in front, or among the rest once it asks nothing of the user any more.
    public let kind: CodeGroup.Kind
    public var id: CodeItem.ID { item.id }

    init(_ item: CodeItem, at now: Date, isPutAway: (CodeItem.ID, CodeWant) -> Bool = { _, _ in false }) {
        let all = CodeState.all(of: item, at: now).map { CodeStatus(item, $0) }
        let left = all.filter { !isPutAway(item.id, $0.want) }
        // While its host does not know, it stands as it did.
        let isUnsure = CodeWant.unsure(of: item, at: now).contains { isPutAway(item.id, $0) }
        self.item = item
        status = all[0]
        front = left.first ?? all[0]
        self.isPutAway = left.isEmpty || isUnsure && ![.broken, .asked].contains(left[0].state.kind)
        hasPutAway = left.count < all.count || isUnsure
        // What came just now is something new, also where nobody has written for long.
        let isLeft = now.timeIntervalSince(all.map(\.latest).reduce(item.changed, max)) >= Self.stands
        kind = isLeft || self.isPutAway ? .rest : front.state.kind
    }
}

/// Rows that ask the same of the user.
public struct CodeGroup: Identifiable, Equatable, Sendable {
    /// What needs the user most comes first.
    public enum Kind: Int, CaseIterable, Sendable {
        /// The user's own, and something is wrong with it.
        case broken
        /// Somebody waits for the user's review.
        case asked
        case ready, running
        /// There is nothing to be done, or nobody knows.
        case rest
    }

    public let kind: Kind
    public let rows: [CodeRow]
    public var id: Kind { kind }
}

/// All that is known, in its order, for whoever shows it.
public struct CodeList: Equatable, Sendable {
    /// `rows` as the book orders them.
    public let rows: [CodeRow]

    public init(_ rows: [CodeRow] = []) { self.rows = rows }

    public var isEmpty: Bool { rows.isEmpty }
    /// The most urgent of those that the user has not put away. Its kind tells whether anything is to be done at all.
    public var first: CodeRow? { rows.first { !$0.isPutAway } }

    /// Those that have rows, in the order of their kinds.
    public var groups: [CodeGroup] {
        CodeGroup.Kind.allCases.compactMap { kind in
            let rows = rows.filter { $0.kind == kind }
            return rows.isEmpty ? nil : CodeGroup(kind: kind, rows: rows)
        }
    }

    public func count(of kind: CodeGroup.Kind) -> Int { rows.count { $0.kind == kind } }
}
