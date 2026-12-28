import Darwin
import Foundation

extension URL {
    /// The same place by its real path, or this very path when there is nothing yet.
    /// File events tell of nothing under a path with a link in it that leads to a folder not made yet.
    public var withoutLinks: URL {
        guard let real = realpath(path(percentEncoded: false), nil) else { return self }
        defer { free(real) }
        return URL(filePath: String(cString: real), directoryHint: hasDirectoryPath ? .isDirectory : .notDirectory)
    }

    /// An ordinary file of this user, and no link to one.
    public var isOwnFile: Bool {
        var facts = stat()
        return lstat(path(percentEncoded: false), &facts) == 0 && facts.st_mode & S_IFMT == S_IFREG && facts.st_uid == getuid()
    }
}
