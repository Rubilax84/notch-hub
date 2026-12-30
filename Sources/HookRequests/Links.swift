import Core
import Darwin
import Foundation

/// Where a file really is that a request names. A repository may hold a link, `NOTES.md` to `~/.zshrc`, and what is written to the one lands in the other.
public struct Links: Sendable {
    /// What the hook on a server says of the paths in a request: `helper/src/links.rs`.
    static let label = "NOTCH_LINKS"
    /// Nobody has looked, though somebody there could.
    static let unseen = "unknown, it was not looked up"

    private let home: URL
    /// The other places that a path leads to, seen from a folder. `nil` where nobody has looked.
    private let ends: @Sendable (_ path: String, _ folder: String?) -> [String]?
    private let isElsewhere: Bool
    /// Whether the files that a request names can be looked at from here.
    public var isOfThisMac: Bool { !isElsewhere }

    public static func ofThisMac(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Links {
        Links(home: home, away: mountsAway, end: destination)
    }

    /// The files are on another computer, of whose hook we have yet to hear. One of before says nothing, and then neither does the card.
    public static func ofServer(home: URL) -> Links { Links(home: home, isElsewhere: true) { _, _ in [] } }

    /// `end` is that of the link at a path, `nil` where there is none, and `away` are the disks that are not of this Mac.
    init(home: URL, away: @escaping @Sendable () -> [String] = { [] }, end: @escaping @Sendable (String) -> String?) {
        self.init(home: home, isElsewhere: false) { path, folder in
            guard let whole = Self.whole(path, from: folder, home) else { return [] }
            // An agent may tidy the path up before it opens it, and then ".." is not the folder above the end of a link.
            let plain = Self.plain(whole), away = away()
            return [plain, whole].compactMap { Self.followed($0, end, away) }.filter { $0 != plain }
        }
    }

    private init(home: URL, isElsewhere: Bool, ends: @escaping @Sendable (String, String?) -> [String]?) {
        (self.home, self.isElsewhere, self.ends) = (home, isElsewhere, ends)
    }

    /// With what the hook on a server has said. Of this Mac no message can tell us anything.
    public func told(by labels: [String: String]) -> Links {
        guard isElsewhere, let said = labels[Self.label] else { return self }
        var ends: [Data: [String]] = [:] // by the bytes: another system may tell names apart that Swift does not
        for entry in said.split(separator: "\u{1E}") {
            let places = entry.split(separator: "\u{1F}", omittingEmptySubsequences: false).map(String.init)
            ends[Data(places[0].utf8)] = Array(places.dropFirst())
        }
        return Links(home: home, isElsewhere: true) { [ends] path, _ in ends[Data(path.utf8)] }
    }

    /// As it is shown, with `~` for the home folder. `nil` where the path says itself where it leads.
    public func target(of path: String, from folder: String?) -> String? {
        guard let ends = ends(path, folder) else { return Self.unseen }
        let shown = ends.compactMap { $0.folder(from: home) }
        return shown.isEmpty ? nil : shown.first == shown.last ? shown[0] : shown.joined(separator: " or ")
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
    /// A disk elsewhere is not looked at: when it is gone nobody comes back from there, and every other request would wait.
    private static func followed(_ path: String, _ end: (String) -> String?, _ away: [String]) -> String? {
        guard path.utf8.count < longest else { return nil }
        var ahead = Array(path.split(separator: "/").reversed()), at: [Substring] = [], links = 0
        while let name = ahead.popLast() {
            if name == "." { continue }
            if name == ".." { _ = at.popLast(); continue }
            at.append(name)
            let place = "/" + at.joined(separator: "/")
            if away.contains(place) { return plain(place + "/" + ahead.reversed().joined(separator: "/")) }
            guard let end = end(place) else { continue }
            links += 1
            guard links <= mostLinks else { return nil }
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

    /// Asked of what the system knows already: it does not ask the disks.
    @Sendable private static func mountsAway() -> [String] {
        var list: UnsafeMutablePointer<statfs>?
        let count = getmntinfo_r_np(&list, MNT_NOWAIT)
        defer { free(list) }
        guard let list, count > 0 else { return [] }
        return UnsafeBufferPointer(start: list, count: Int(count)).filter { $0.f_flags & UInt32(MNT_LOCAL) == 0 }.map { disk in
            withUnsafeBytes(of: disk.f_mntonname) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        }
    }
}
