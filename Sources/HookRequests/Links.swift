import Core
import Darwin
import Foundation

/// Where a file really is that a request names. A repository may hold a link, `NOTES.md` to `~/.zshrc`, and what is written to the one lands in the other.
public struct Links: Sendable {
    /// The end of the link at a path, `nil` where there is none.
    private let end: @Sendable (String) -> String?
    /// `nil` where nobody can look from here.
    private let home: URL?

    /// The files are on another computer.
    public static let unknown = Links(home: nil) { _ in nil }

    public static func ofThisMac(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Links { Links(home: home, end: destination) }

    init(home: URL?, end: @escaping @Sendable (String) -> String?) {
        self.home = home
        self.end = end
    }

    /// As it is shown, with `~` for the home folder. `nil` where the path says itself where it leads.
    public func target(of path: String, from folder: String?) -> String? {
        guard let home, let whole = Self.whole(path, from: folder, home) else { return nil }
        // An agent may tidy the path up before it opens it, and then ".." is not the folder above the end of a link.
        let plain = Self.plain(whole)
        let ends = [plain, whole].compactMap(followed).filter { $0 != plain }.compactMap { $0.folder(from: home) }
        return ends.isEmpty ? nil : ends.first == ends.last ? ends[0] : ends.joined(separator: " or ")
    }

    /// The names under which tools take a path.
    private static let pathFields = ["file_path", "notebook_path", "path"]
    /// Of one path and of one walk, as the system has it: what is longer, or goes round, nobody can open.
    private static let longest = Int(PATH_MAX), mostLinks = 40
    /// Links of macOS itself, which lead nowhere else.
    private static let ownOfTheSystem: Set = ["tmp", "var", "etc"]

    /// Says of each path in a tool's input that it leads elsewhere.
    public func parts(of input: [String: JSONValue], from folder: String?) -> [PermissionRequest.Part] {
        Self.pathFields.compactMap { input[$0]?.string.flatMap { target(of: $0, from: folder) }.map(Self.part) }
    }

    public static func part(_ target: String) -> PermissionRequest.Part { .init(field: "leads to", target) }

    private static func whole(_ path: String, from folder: String?, _ home: URL) -> String? {
        if path.hasPrefix("/") { return path }
        if path == "~" || path.hasPrefix("~/") { return home.path(percentEncoded: false) + path.dropFirst() }
        return folder.map { $0 + "/" + path }
    }

    /// By the words of the path alone.
    private static func plain(_ path: String) -> String {
        var names: [Substring] = []
        for name in path.split(separator: "/") where name != "." {
            if name == ".." { _ = names.popLast() } else { names.append(name) }
        }
        if let first = names.first, ownOfTheSystem.contains(String(first)) { names.insert("private", at: 0) }
        return "/" + names.joined(separator: "/")
    }

    /// As the system goes: name by name, so that ".." is the folder above the end of a link, and also to where nothing is yet.
    private func followed(_ path: String) -> String? {
        guard path.utf8.count < Self.longest else { return nil }
        var ahead = Array(path.split(separator: "/").reversed()), at: [Substring] = [], links = 0
        while let name = ahead.popLast() {
            if name == "." { continue }
            if name == ".." { _ = at.popLast(); continue }
            at.append(name)
            guard let end = end("/" + at.joined(separator: "/")) else { continue }
            links += 1
            guard links <= Self.mostLinks else { return nil }
            if end.hasPrefix("/") { at = [] } else { at.removeLast() }
            ahead += end.split(separator: "/").reversed()
        }
        return "/" + at.joined(separator: "/")
    }

    @Sendable private static func destination(_ path: String) -> String? {
        var bytes = [UInt8](repeating: 0, count: longest)
        let count = readlink(path, &bytes, bytes.count)
        return count > 0 ? String(decoding: bytes.prefix(count), as: UTF8.self) : nil
    }
}
