import Foundation
import RemoteHosts

/// The names the user has given to servers in `~/.ssh/config`. Nothing else in it is looked at but whom a name signs in as: `git` is no server
/// to work on, only a place for code.
public struct SSHNames: Sendable {
    /// As `ssh` itself has it.
    private static let deepest = 16
    private static let mostFiles = 200
    private static let mostBytes = 1_048_576

    private let folder: URL

    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        folder = home.appending(path: ".ssh", directoryHint: .isDirectory)
    }

    /// In the order in which they stand there, each once.
    public func all() -> [RemoteHost] {
        var reading = Reading()
        read(folder.appending(path: "config", directoryHint: .notDirectory), depth: 0, into: &reading)
        reading.endBlock()
        return reading.found
    }

    private struct Reading {
        var found: [RemoteHost] = []
        var files = 0
        /// Of the block that is being read.
        var names: [RemoteHost] = []
        var isForCode = false

        mutating func endBlock() {
            if !isForCode { found += names.filter { !found.contains($0) } }
            (names, isForCode) = ([], false)
        }
    }

    private func read(_ file: URL, depth: Int, into reading: inout Reading) {
        guard depth <= Self.deepest, reading.files < Self.mostFiles, let text = Self.text(of: file) else { return }
        reading.files += 1
        for line in text.split(whereSeparator: \.isNewline) {
            var words = Self.words(line)
            guard !words.isEmpty else { continue }
            switch words.removeFirst().lowercased() {
            case "host":
                reading.endBlock()
                // A pattern stands for many, and is no name.
                reading.names = words.filter { !$0.contains(where: "*?!".contains) }.compactMap(RemoteHost.init)
            case "match": reading.endBlock()
            case "user": if words.first == "git" { reading.isForCode = true }
            case "include": for file in words.flatMap(files) { read(file, depth: depth + 1, into: &reading) }
            default: break
            }
        }
    }

    /// `Host a b`, `Host=a`, `Host "a"`. What comes after a `#` is a remark.
    private static func words(_ line: Substring) -> [String] {
        let line = line.prefix { $0 != "#" }
        guard let end = line.drop(while: \.isWhitespace).firstIndex(where: { $0.isWhitespace || $0 == "=" }) else { return [] }
        let rest = line[end...].drop { $0.isWhitespace || $0 == "=" }
        return [line[..<end].trimmingCharacters(in: .whitespaces)] + rest.split(whereSeparator: \.isWhitespace).map { $0.trimmingCharacters(in: ["\""]) }
    }

    /// Those an `Include` means, which may be a pattern.
    private func files(_ pattern: String) -> [URL] {
        let home = folder.deletingLastPathComponent()
        let place = pattern.hasPrefix("/") ? URL(filePath: pattern) : pattern.hasPrefix("~/") ? home.appending(path: pattern.dropFirst(2)) : folder.appending(path: pattern)
        var found = glob_t()
        defer { globfree(&found) }
        guard glob(place.path(percentEncoded: false), 0, nil, &found) == 0 else { return [] }
        return (0..<Int(found.gl_pathc)).compactMap { found.gl_pathv[$0].map { URL(filePath: String(cString: $0)) } }
    }

    /// Opening a pipe would wait for somebody to write into it.
    private static func text(of file: URL) -> String? {
        let file = file.resolvingSymlinksInPath()
        guard (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true, let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: mostBytes)).map { String(decoding: $0, as: UTF8.self) }
    }
}
