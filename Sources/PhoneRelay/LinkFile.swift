import Foundation

/// What the hub keeps of a chat it is connected with.
public struct KeptLink: Equatable, Sendable {
    public let secret: PhoneSecret
    /// The relay forgets it, and the settings are to say with whom.
    public let name: String?

    public init(secret: PhoneSecret, name: String?) { (self.secret, self.name) = (secret, name) }
}

/// It could not be written down.
public struct LinkNotKept: Error, Equatable {}

public protocol LinkKeeping: Sendable {
    /// `nil` when there is none, or nothing that makes sense.
    func link() async -> KeptLink?
    func keep(_ link: KeptLink) async throws(LinkNotKept)
    func drop() async
}

/// One file that only the user can read, in a folder of its own that is in no backup. Never touched on the main thread.
public struct LinkFile: LinkKeeping {
    private struct Written: Codable { let secret: String, name: String? }

    private static let mostBytes = 4096

    private let folder: URL
    private var place: URL { folder.appending(path: "link.json", directoryHint: .notDirectory) }
    /// One name, so that what was broken off is written over.
    private var part: URL { place.appendingPathExtension("part") }

    public init(in folder: URL = .applicationSupportDirectory.appending(path: "NotchHub/phone", directoryHint: .isDirectory)) { self.folder = folder }

    @concurrent public func link() async -> KeptLink? {
        guard let file = try? FileHandle(forReadingFrom: place), let bytes = try? file.read(upToCount: Self.mostBytes),
              let written = try? JSONDecoder().decode(Written.self, from: bytes), let secret = PhoneSecret(written.secret) else { return nil }
        return KeptLink(secret: secret, name: written.name)
    }

    @concurrent public func keep(_ link: KeptLink) async throws(LinkNotKept) {
        // Nobody else can read it at any moment, and it stands in its place whole or not at all.
        let part = part, files = FileManager.default
        do {
            let bytes = try JSONEncoder().encode(Written(secret: link.secret.text, name: link.name))
            try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path(percentEncoded: false)) // it may have been there
            var apart = URLResourceValues(), folder = folder
            apart.isExcludedFromBackup = true
            try folder.setResourceValues(apart)
            try? files.removeItem(at: part)
            guard files.createFile(atPath: part.path(percentEncoded: false), contents: bytes, attributes: [.posixPermissions: 0o600]),
                  rename(part.path(percentEncoded: false), place.path(percentEncoded: false)) == 0 else { throw LinkNotKept() }
        } catch {
            try? files.removeItem(at: part)
            throw LinkNotKept()
        }
    }

    @concurrent public func drop() async {
        for file in [place, part] { try? FileManager.default.removeItem(at: file) }
        rmdir(folder.path(percentEncoded: false)) // only when it is empty
    }
}
