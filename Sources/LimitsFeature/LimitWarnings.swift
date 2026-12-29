import Limits

/// A window and whose it is.
struct LimitWarning: Equatable {
    let owner: LimitOwner
    let window: LimitWindow
}

/// Which limits near their end the closed notch has still to tell of: each until the hub was open with it. Nobody can do anything about
/// one, and it must not stand before agents at work for days. It is told again once it has begun anew and is near its end again.
struct LimitWarnings {
    private struct Limit: Hashable {
        let owner: LimitOwner
        let minutes: Int
        let models: String?

        init(_ warning: LimitWarning) { (owner, minutes, models) = (warning.owner, warning.window.minutes, warning.window.models) }
    }

    private var near: [LimitWarning] = []
    private var seen: Set<Limit> = []

    /// The fullest of those not seen yet.
    var front: LimitWarning? { unseen.max { LimitWindow.isLess($0.window, $1.window) } }
    var unseen: [LimitWarning] { near.filter { !seen.contains(Limit($0)) } }

    /// `all` are the windows that hold now, always in the same order: of two that are as full one is told, not now this and now that one.
    mutating func settle(_ all: [LimitWarning]) {
        near = all.filter(\.window.isNear)
        seen.formIntersection(near.map(Limit.init))
    }

    mutating func markSeen() { seen = Set(near.map(Limit.init)) }
}
