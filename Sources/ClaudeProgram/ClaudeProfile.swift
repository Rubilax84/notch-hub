import Foundation

/// A login of Claude's, and the folder where it keeps what belongs to it.
public struct ClaudeProfile: Sendable {
    public let folder: URL
    /// `nil` for the usual one.
    public let name: String?

    public init(folder: URL, name: String?) {
        self.folder = folder
        self.name = name
    }

    /// Claude's own notes about the login, not a file of keys. The usual one's lies beside its folder. A folder without one is none of
    /// Claude's, whatever it is called.
    public var accountFile: URL { (name == nil ? folder.deletingLastPathComponent() : folder).appending(path: ".claude.json") }
}
