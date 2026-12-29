/// Why another computer was not reached, as far as the user can do something about it.
public enum Obstacle: Equatable, Sendable, CaseIterable {
    /// Nobody has this name.
    case unknownName
    case noAnswer
    /// There is no way to it. macOS says so too for an address in the local network, for as long as the user has not let this app into that.
    case noWay
    /// It was never signed in to from this Mac, so nobody can say whether it is the right one.
    case unknownKey
    /// It is not the one that had this name before.
    case changedKey
    /// It does not let this user in.
    case refused
}
