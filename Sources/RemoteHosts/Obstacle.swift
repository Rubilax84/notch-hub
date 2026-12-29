/// Why another computer was not reached, as far as the user can do something about it.
public enum Obstacle: Equatable, Sendable, CaseIterable {
    /// Nobody has this name.
    case unknownName
    case noAnswer
    /// It was never signed in to from this Mac, so nobody can say whether it is the right one.
    case unknownKey
    /// It is not the one that had this name before.
    case changedKey
    /// It does not let this user in.
    case refused
}
