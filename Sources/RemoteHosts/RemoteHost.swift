/// Another computer by the name the user has typed for it: that of a server, or of an entry in the user's own `~/.ssh/config`.
public struct RemoteHost: Hashable, Sendable {
    private static let most = 255
    private static let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-@".utf8)

    public let name: String

    /// `nil` for what is no name. One that begins with "-" would be an option to `ssh`.
    public init?(_ typed: String) {
        guard !typed.isEmpty, typed.utf8.count <= Self.most, typed.utf8.allSatisfy(Self.allowed.contains), !typed.hasPrefix("-") else { return nil }
        name = typed
    }
}
