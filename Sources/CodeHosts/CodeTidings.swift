import Foundation

/// What has happened since the user last looked: a build of theirs that failed, a review newly asked.
public struct CodeTidings: Equatable, Sendable {
    public private(set) var failures: Set<CodeItem.ID> = []
    public private(set) var reviews: Set<CodeItem.ID> = []
    /// The commit whose failure is known already. A build that is started again and fails again is no news.
    private var failed: [CodeItem.ID: String] = [:]
    private var asked: Set<CodeItem.ID> = []

    public init() {}

    /// `items` were told just now, `all` is everything that is known with them. What was there before we first looked `isOld`.
    public mutating func hear(_ items: [CodeItem], of all: [CodeItem], isOld: Bool, at now: Date) {
        for item in items {
            if Self.hasFailed(item, at: now), failed.updateValue(item.commit, forKey: item.id) != item.commit, !isOld { failures.insert(item.id) }
            if Self.isAsked(item), asked.insert(item.id).inserted, !isOld { reviews.insert(item.id) }
        }
        settle(all, at: now)
    }

    /// What is over is no news any more, and may be news again.
    public mutating func settle(_ all: [CodeItem], at now: Date) {
        failures.formIntersection(all.filter { Self.hasFailed($0, at: now) }.map(\.id))
        let there = Set(all.map(\.id))
        failed = failed.filter { there.contains($0.key) }
        asked.formIntersection(all.filter(Self.isAsked).map(\.id))
        reviews.formIntersection(asked)
    }

    public mutating func markSeen() {
        failures = []
        reviews = []
    }

    private static func hasFailed(_ item: CodeItem, at now: Date) -> Bool { !isAsked(item) && item.build?.state(at: now) == .failed }
    private static func isAsked(_ item: CodeItem) -> Bool { item.request?.role == .reviewer }
}
