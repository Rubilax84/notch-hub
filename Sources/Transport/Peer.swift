import Darwin
import Foundation
import MachO
import Security

/// Who is at the other end of a socket.
enum Peer {
    static func isOwned(by user: uid_t, _ socket: Socket) -> Bool {
        var owner = uid_t(), group = gid_t()
        return getpeereid(socket.descriptor, &owner, &group) == 0 && owner == user
    }

    /// Found by the audit token, which a reused process id does not match.
    static func code(of socket: Socket) -> SecCode? {
        var token = audit_token_t()
        var size = socklen_t(MemoryLayout<audit_token_t>.size)
        guard getsockopt(socket.descriptor, SOL_LOCAL, LOCAL_PEERTOKEN, &token, &size) == 0,
              size == socklen_t(MemoryLayout<audit_token_t>.size) else { return nil }
        let attributes = [kSecGuestAttributeAudit: withUnsafeBytes(of: token) { Data($0) }] as CFDictionary
        var code: SecCode?
        return SecCodeCopyGuestWithAttributes(nil, attributes, [], &code) == errSecSuccess ? code : nil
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

    func isMet(by socket: Socket) -> Bool {
        Peer.code(of: socket).map { SecCodeCheckValidity($0, [], requirement) == errSecSuccess } ?? false
    }

    /// A piece of text in the program's own file, put there by build-app.sh and covered by its signature. `image`: `#dsohandle` of the caller.
    public init?(builtInto image: UnsafeRawPointer, section: String = "__requirement") {
        var size: UInt = 0
        guard let start = getsectiondata(image.assumingMemoryBound(to: mach_header_64.self), "__TEXT", section, &size) else { return nil }
        self.init(String(decoding: UnsafeBufferPointer(start: start, count: Int(size)), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

/// Whose program is at the other end, as far as Apple vouches for it.
public struct CodeSigner: Equatable, Sendable {
    public let team: String
    public let identifier: String
    /// What the app calls itself. A plain program has none.
    public let name: String?

    public init(team: String, identifier: String, name: String?) { (self.team, self.identifier, self.name) = (team, identifier, name) }

    init?(at socket: Socket) {
        guard let code = Peer.code(of: socket), let trusted = Self.trusted, SecCodeCheckValidity(code, [], trusted) == errSecSuccess else { return nil }
        var file: SecStaticCode?, facts: CFDictionary?
        guard SecCodeCopyStaticCode(code, [], &file) == errSecSuccess, let file,
              SecCodeCopySigningInformation(file, SecCSFlags(rawValue: kSecCSSigningInformation), &facts) == errSecSuccess,
              let facts = facts as? [String: Any], let team = facts[kSecCodeInfoTeamIdentifier as String] as? String,
              let identifier = facts[kSecCodeInfoIdentifier as String] as? String else { return nil }
        let about = facts[kSecCodeInfoPList as String] as? [String: Any]
        self.init(team: team, identifier: identifier, name: (about?["CFBundleDisplayName"] ?? about?["CFBundleName"]) as? String)
    }

    /// A certificate that Apple has given out. What anybody can sign for themselves says nothing.
    private nonisolated(unsafe) static let trusted: SecRequirement? = { // never changes
        var made: SecRequirement?
        SecRequirementCreateWithString("anchor apple generic" as CFString, [], &made)
        return made
    }()
}
