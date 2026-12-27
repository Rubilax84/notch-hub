import Foundation

/// A page of the host that was asked. What a host tells may name any address, so no other can be made into one.
public struct CodeLink: Hashable, Sendable {
    public let url: URL

    /// `address` is that of the host, such as `github.com`.
    public init?(_ text: String?, on address: String) {
        guard let text, let parts = URLComponents(string: text), parts.scheme?.lowercased() == "https",
              parts.host?.lowercased() == address.lowercased(), parts.user == nil, parts.password == nil, parts.port == nil,
              let url = parts.url else { return nil }
        self.url = url
    }
}
