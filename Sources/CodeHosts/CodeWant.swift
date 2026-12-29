import Foundation

/// What is said of an item, told apart from the next time that the same is said. The user can be done with it.
public struct CodeWant: Equatable, Sendable {
    /// Of a build another one for each commit. One that is started again on the same commit passes through "running" in between.
    /// The settings keep it: what an earlier version has written has to go on being the same.
    public let what: String
    /// When it came to stand so, where the host tells. The time of a mere change is not it.
    public let since: Date?

    init(_ item: CodeItem, _ state: CodeState) {
        what = switch state {
        case .failed: "failed \(item.commit)"
        case .conflict: "conflict"
        case .changesRequested: "changes requested"
        case .reviewAsked: "review asked"
        case .ready: "ready"
        case .running: "running \(item.commit)"
        case .inReview: "in review"
        case .passed: "passed \(item.commit)"
        case .open: "open"
        case .draft: "draft"
        case .stopped: "stopped \(item.commit)"
        case .waitsForJob: "waits for a job \(item.commit)"
        case .unknown: "no result \(item.commit)"
        }
        since = [.changesRequested, .reviewAsked].contains(state) ? item.request?.since : nil
    }

    /// What may be so of an item without its host knowing just now: GitHub says so for a while after each push to the branch it is to go into.
    static func unsure(of item: CodeItem, at now: Date) -> [CodeWant] {
        guard let request = item.request, request.role == .author else { return [] }
        var states: [CodeState] = request.knowsConflict ? [] : [.conflict]
        if request.standing == .unknown {
            states.append(.changesRequested)
            // "Open" is all that is certain. Of any other state it is known that it is none of these.
            if CodeState.all(of: item, at: now) == [.open] { states += [.ready, .inReview] }
        }
        return states.map { CodeWant(item, $0) }
    }
}

extension CodeBook {
    /// Whether the same is still to be said of an item. `nil` when its host does not know just now.
    public func wants(_ id: CodeItem.ID, _ what: String, at now: Date) -> Bool? {
        let all = items(at: now).filter { $0.id == id }
        if all.contains(where: { item in CodeState.all(of: item, at: now).contains { CodeWant(item, $0).what == what } }) { return true }
        return all.contains { CodeWant.unsure(of: $0, at: now).contains { $0.what == what } } ? nil : false
    }
}
