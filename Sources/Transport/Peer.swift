import Darwin
import Foundation
import Security

/// Who is at the other end of a socket.
enum Peer {
    static func isOwned(by user: uid_t, _ socket: Socket) -> Bool {
        var owner = uid_t(), group = gid_t()
        return getpeereid(socket.descriptor, &owner, &group) == 0 && owner == user
    }
}

/// What the code of the listening app has to be, in Apple's requirement language:
/// a `cdhash` for a build signed ad hoc, an identifier and a certificate later.
public struct CodeRequirement: @unchecked Sendable { // a SecRequirement never changes
    private let requirement: SecRequirement

    public init?(_ text: String) {
        var made: SecRequirement?
        guard SecRequirementCreateWithString(text as CFString, [], &made) == errSecSuccess, let made else { return nil }
        requirement = made
    }

    public init?(contentsOf file: URL) {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return nil }
        self.init(text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Asks by the audit token, which a reused process id does not match.
    func isMet(by socket: Socket) -> Bool {
        var token = audit_token_t()
        var size = socklen_t(MemoryLayout<audit_token_t>.size)
        guard getsockopt(socket.descriptor, SOL_LOCAL, LOCAL_PEERTOKEN, &token, &size) == 0,
              size == socklen_t(MemoryLayout<audit_token_t>.size) else { return false }
        let attributes = [kSecGuestAttributeAudit: withUnsafeBytes(of: token) { Data($0) }] as CFDictionary
        var code: SecCode?
        guard SecCodeCopyGuestWithAttributes(nil, attributes, [], &code) == errSecSuccess, let code else { return false }
        return SecCodeCheckValidity(code, [], requirement) == errSecSuccess
    }
}
