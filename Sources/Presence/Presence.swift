/// Whether somebody is at the Mac, as far as it can tell.
public struct Absence: Equatable, Sendable {
    public let isLocked: Bool
    /// Since the last key, click or movement.
    public let idle: Duration

    public init(isLocked: Bool, idle: Duration) { (self.isLocked, self.idle) = (isLocked, idle) }
}

/// Knows whether somebody is at the Mac. Asked only when there is something to tell.
@MainActor
public protocol PresenceSource {
    func absence() -> Absence
    /// `onLock` is called when the screen is locked, until `stop`.
    func start(onLock: @escaping @MainActor @Sendable () -> Void)
    func stop()
}
