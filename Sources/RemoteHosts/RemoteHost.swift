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

/// Kept as its name. What is no name any more is not read.
extension RemoteHost: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let host = RemoteHost(try container.decode(String.self)) else { throw DecodingError.dataCorruptedError(in: container, debugDescription: "no name of a server") }
        self = host
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(name)
    }
}
