import Foundation
import Testing
import TestSupport
@testable import SystemWatch

struct LinesFromTheEndTests {
    private let home: ScratchHome
    init() throws { home = try ScratchHome() }

    private func record(_ text: String, name: String = "s.jsonl") throws -> String { try home.write(name, text).path(percentEncoded: false) }
    /// The first of those that begin with an `a`, from the end.
    private func last(_ path: String?, skipping others: Set<String> = []) -> String? {
        LinesFromTheEnd(of: path)?.last(with: Data("a".utf8)) { line in
            let text = String(decoding: line, as: UTF8.self)
            #expect(text.contains("a"), "only those with the mark are read")
            return others.contains(text) ? nil : text
        }
    }

    @Test func itIsTheLastOneThatIsMadeSomethingOf() throws {
        let path = try record("a1\na2\nb\na3\nb\n")
        #expect(last(path) == "a3" && last(path, skipping: ["a3"]) == "a2" && last(path, skipping: ["a3", "a2", "a1"]) == nil)
        #expect(try last(record("b\na4")) == "a4", "without an end")
        #expect(try last(record("")) == nil && last(record("b\n\n")) == nil)
    }

    @Test func onlyAnOrdinaryFileOfThisUserByItsWholePathIsOpened() throws {
        let path = try record("a\n"), link = home.url.appending(path: "link.jsonl"), pipe = home.url.appending(path: "pipe.jsonl")
        #expect(last(path) == "a" && last(nil) == nil && last("s.jsonl") == nil && last(path + "x") == nil && last(home.url.appending(path: "none.jsonl").path) == nil)
        #expect(try last(record("a\n", name: "s.json")) == nil)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: URL(filePath: path))
        #expect(mkfifo(pipe.path, 0o600) == 0)
        #expect(last(link.path) == nil && last(pipe.path) == nil, "a pipe would wait for somebody to write")
        let up = String(repeating: "../", count: 60) + path.dropFirst()
        #expect(FileManager.default.fileExists(atPath: up) && last(up) == nil, "where it leads depends on who asks")
    }

    /// Read from the end in pieces of 1 MB: a line may lie in two of them, or in several, or begin where one does.
    @Test(arguments: [0, 1, 1_048_574, 1_048_575, 1_048_576, 1_048_577, 3_000_000]) func linesAreWholeWhereverTheyLie(size: Int) throws {
        let long = String(repeating: "b", count: size)
        #expect(try last(record("a1\n\(long)\n")) == "a1")
        let found = try last(record("a1\na2\(long)\nb\n"))
        #expect(found == "a2" + long)
    }

    @Test func whatIsTooFarBackIsNotLookedFor() throws {
        let most = 16 * 1_048_576
        #expect(try last(record("a1\n" + String(repeating: "b", count: most - 3) + "\n")) == nil, "its beginning is out of reach")
        #expect(try last(record("x\na1\n" + String(repeating: "b", count: most - 5) + "\n")) == "a1", "all of it and the end of the line before are within")
    }
}
