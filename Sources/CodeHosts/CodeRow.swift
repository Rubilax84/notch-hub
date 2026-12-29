import Foundation

/// The one thing that is said of an item, what needs the user first.
public enum CodeState: CaseIterable, Sendable {
    case failed, changesRequested, conflict
    case reviewAsked
    case ready
    case running
    /// The user's own, and it is others who have to look at it.
    case inReview
    case passed, open, draft, stopped
    /// A build that has told nothing. A request is at least open.
    case unknown

    /// Where it stands in the list.
    public var kind: CodeGroup.Kind {
        switch self {
        case .failed, .changesRequested, .conflict: .broken
        case .reviewAsked: .asked
        case .ready: .ready
        case .running: .running
        case .inReview, .passed, .open, .draft, .stopped, .unknown: .rest
        }
    }

    init(_ item: CodeItem, at now: Date) {
        let build = item.build?.state(at: now)
        guard let request = item.request else {
            self = build.map(Self.init) ?? .unknown
            return
        }
        if request.role == .reviewer {
            self = .reviewAsked
        } else if build == .failed {
            self = .failed
        } else if request.standing == .conflict {
            self = .conflict
        } else if request.standing == .changesRequested {
            self = .changesRequested
        } else if build == .running {
            self = .running
        } else if request.isDraft {
            self = .draft
        } else if build == .stopped {
            self = .stopped
        } else if request.standing == .inReview {
            self = .inReview
        } else {
            // One check that never ends must not hide what else is known, but nothing is ready with it either.
            self = request.standing == .ready && build != .unknown ? .ready : .open
        }
    }

    private init(_ build: CodeBuild.State) {
        self = switch build {
        case .passed: .passed
        case .failed: .failed
        case .running: .running
        case .stopped: .stopped
        case .unknown: .unknown
        }
    }
}

public struct CodeRow: Identifiable, Equatable, Sendable {
    /// Somebody may keep a request open for years. After this it asks nothing of the user any more.
    static let stands: TimeInterval = 14 * 24 * 60 * 60

    public let item: CodeItem
    public let state: CodeState
    /// When that began. `nil` where the host does not tell: most of them keep only the time of the last change of any kind.
    public let began: Date?
    /// Of all that is known the last: the beginning of the state, or else any change.
    public let latest: Date
    /// `nil` for one that wants nothing.
    public let want: CodeWant?
    /// The user has seen that it stands so, and wants to hear no more of it.
    public let isPutAway: Bool
    /// Where it stands in the list: by its state, or among the rest once it asks nothing of the user any more.
    public let kind: CodeGroup.Kind
    public var id: CodeItem.ID { item.id }

    init(_ item: CodeItem, at now: Date, isPutAway: (CodeItem.ID, CodeWant) -> Bool = { _, _ in false }) {
        self.item = item
        state = CodeState(item, at: now)
        want = CodeWant(item, state)
        self.isPutAway = want.map { isPutAway(item.id, $0) } ?? false
        began = switch state {
        case .failed, .passed, .stopped: item.build?.ended
        case .reviewAsked, .changesRequested: item.request?.since
        case .conflict, .ready, .running, .inReview, .open, .draft, .unknown: nil
        }
        latest = began ?? (state == .running ? item.build?.since : nil) ?? item.changed
        // A build that failed just now is something new, also where nobody has written for long.
        let isLeft = now.timeIntervalSince(max(latest, item.changed)) >= Self.stands
        kind = isLeft || self.isPutAway ? .rest : state.kind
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
