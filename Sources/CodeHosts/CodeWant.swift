import Foundation

/// What an item wants of the user, told apart from the next time that it wants the same.
public struct CodeWant: Equatable, Sendable {
    /// Another one for each failed commit. A build that is started again on the same commit passes through "running" in between.
    public let what: String
    /// When it came to want it, where the host tells. The time of a mere change is not it.
    public let since: Date?

    /// `nil` for what wants nothing.
    init?(_ item: CodeItem, _ state: CodeState) {
        switch state {
        case .failed: (what, since) = ("failed \(item.commit)", nil)
        case .changesRequested: (what, since) = ("changes requested", item.request?.since)
        case .conflict: (what, since) = ("conflict", nil)
        case .reviewAsked: (what, since) = ("review asked", item.request?.since)
        case .ready, .running, .inReview, .passed, .open, .draft, .stopped, .unknown: return nil
        }
    }
}

extension CodeBook {
    /// Whether an item still wants the same. `nil` when its host does not know just now how it stands: GitHub says so for a while after
    /// each push to the branch it is to go into.
    public func wants(_ id: CodeItem.ID, _ what: String, at now: Date) -> Bool? {
        let all = items(at: now).filter { $0.id == id }
        if all.contains(where: { CodeWant($0, CodeState($0, at: now))?.what == what }) { return true }
        return all.contains { $0.request?.standing == .unknown } ? nil : false
    }
}
