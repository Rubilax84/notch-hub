import Foundation

/// What has happened since the user last looked: a review newly asked.
public struct CodeTidings: Equatable, Sendable {
    public private(set) var reviews: Set<CodeItem.ID> = []
    private var asked: Set<CodeItem.ID> = []

    public init() {}

    /// `items` were told just now, `all` is everything that is known with them. What was there before we first looked `isOld`.
    public mutating func hear(_ items: [CodeItem], of all: [CodeItem], isOld: Bool) {
        for item in items {
            if Self.isAsked(item), asked.insert(item.id).inserted, !isOld { reviews.insert(item.id) }
        }
        settle(all)
    }

    /// What is over is no news any more, and may be news again.
    public mutating func settle(_ all: [CodeItem]) {
        asked.formIntersection(all.filter(Self.isAsked).map(\.id))
        reviews.formIntersection(asked)
    }

    public mutating func markSeen() { reviews = [] }

    private static func isAsked(_ item: CodeItem) -> Bool { item.request?.role == .reviewer }
}
