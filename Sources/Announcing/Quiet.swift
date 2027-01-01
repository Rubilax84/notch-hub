/// Why nothing may be said now. What is missed meanwhile is never said later. That the displays are dark is no reason.
public struct Quiet: Equatable, Sendable {
    /// What the user can do something about, or has done, comes first.
    public enum Reason: CaseIterable, Sendable {
        /// The hub's own switch.
        case muted
        /// The user has the hub open, and sees it.
        case looking
        case locked
        /// Somebody else's session is on the screen.
        case away
        /// The Mac sleeps, or has just woken.
        case asleep
        /// Another program listens to the microphone.
        case call
        case voiceOver
        /// There is nothing to be heard through, or it is turned down to nothing.
        case noSound
    }

    public var reasons: Set<Reason>
    public init(_ reasons: Set<Reason> = []) { self.reasons = reasons }

    /// The one to tell of.
    public var reason: Reason? { Reason.allCases.first(where: reasons.contains) }
}

/// Knows whether it is a time to be quiet. Asked only when there is something to say.
@MainActor
public protocol QuietSource {
    func quiet() async -> Quiet
    /// The one thing that keeps even an example from being said.
    func isInCall() async -> Bool
}
