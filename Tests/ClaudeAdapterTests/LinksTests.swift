@testable import ClaudeAdapter
import Core
import Foundation
@testable import HookRequests
import Synchronization
import Testing
import Transport

/// A home with a repository in it that holds links. The folder of the tests is itself behind a link of macOS, `/var`.
private final class Repository {
    let home: URL
    var repo: String { home.path(percentEncoded: false) + "/repo" }

    init() throws {
        home = FileManager.default.temporaryDirectory.appending(path: "links-\(UUID().uuidString)")
        for folder in ["repo/docs", "elsewhere"] { try FileManager.default.createDirectory(at: home.appending(path: folder), withIntermediateDirectories: true) }
        for (link, end) in [
            ("repo/NOTES.md", "../.zshrc"), ("repo/assets", "../elsewhere"), ("repo/again.md", "NOTES.md"), ("repo/round", "round"),
            ("repo/hosts", "/etc/hosts"), ("repo/within.md", "docs/a.md"),
        ] { try FileManager.default.createSymbolicLink(atPath: home.appending(path: link).path(percentEncoded: false), withDestinationPath: end) }
    }
    deinit { try? FileManager.default.removeItem(at: home) }

    /// With the home as macOS really has it, for that is how a link is followed.
    var links: Links { .ofThisMac(home: URL(filePath: "/private" + home.path(percentEncoded: false))) }
}

struct LinksTests {
    private let repository: Repository
    init() throws { repository = try Repository() }

    /// The file behind a link may not be there yet: a write makes it.
    @Test(arguments: [
        ("NOTES.md", "~/.zshrc"), ("./NOTES.md", "~/.zshrc"), ("again.md", "~/.zshrc"), ("assets/.zshenv", "~/elsewhere/.zshenv"), ("assets/new/x", "~/elsewhere/new/x"),
        ("hosts", "/private/etc/hosts"), ("within.md", "~/repo/docs/a.md"), ("assets/", "~/elsewhere"),
        ("assets/../x", "~/x"), ("assets/../NOTES.md", "~/.zshrc or ~/NOTES.md"),
        ("README.md", nil), ("docs/a.md", nil), ("docs/../README.md", nil), ("docs//./a.md", nil), ("nothing/here", nil), ("round", nil), ("", nil),
    ] as [(String, String?)])
    func tellsWhereAPathLeads(path: String, end: String?) {
        #expect(repository.links.target(of: path, from: repository.repo) == end)
        guard !path.isEmpty else { return }
        #expect(repository.links.target(of: repository.repo + "/" + path, from: nil) == end, "by its whole path too")
    }

    @Test func aPathIsTakenAsAnAgentTakesIt() {
        let links = repository.links
        #expect(links.target(of: "~/repo/NOTES.md", from: "/") == "~/.zshrc" && links.target(of: "~", from: "/") == nil)
        #expect(links.target(of: "NOTES.md", from: nil) == nil, "nobody knows where it begins")
        // Made longer than the system takes, but not than an agent that tidies it up.
        let padded = repository.repo + String(repeating: "/.", count: 2000) + "/NOTES.md"
        #expect(links.target(of: padded, from: nil) == "~/.zshrc")
        #expect(links.target(of: "/" + String(repeating: "a/", count: 100_000), from: nil) == nil)
        #expect(Links.ofServer(home: repository.home).target(of: repository.repo + "/NOTES.md", from: nil) == nil, "nobody there has said anything")
    }

    /// As `helper/src/links.rs` writes it.
    @Test func whatTheHookOnAServerSaysIsTaken() {
        let said = "NOTES.md\u{1F}/home/dev/.bashrc\u{1E}both\u{1F}/a\u{1F}/b\u{1E}README.md\u{1E}", labels = ["NOTCH_LINKS": said]
        let there = Links.ofServer(home: URL(filePath: "/home/dev")).told(by: labels)
        func end(_ path: String) -> String? { there.target(of: path, from: "/home/dev/shop") }
        #expect(end("NOTES.md") == "~/.bashrc" && end("both") == "/a or /b" && end("README.md") == nil)
        #expect(end("other.md") == "unknown, it was not looked up" && end("") == "unknown, it was not looked up")
        #expect(Links.ofServer(home: URL(filePath: "/home/dev")).told(by: [:]).target(of: "NOTES.md", from: nil) == nil, "a hook of before")
        // Two names to Linux, one to Swift.
        let accents = Links.ofServer(home: URL(filePath: "/h")).told(by: ["NOTCH_LINKS": "\u{E9}\u{1F}/x\u{1E}e\u{301}\u{1E}"])
        #expect(accents.target(of: "\u{E9}", from: nil) == "/x" && accents.target(of: "e\u{301}", from: nil) == nil)
        #expect(repository.links.told(by: ["NOTCH_LINKS": "NOTES.md\u{1E}"]).target(of: "NOTES.md", from: repository.repo) == "~/.zshrc", "this Mac is looked at")
    }

    @Test func aCardFromAServerTellsItToo() throws {
        let json = #"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/home/dev","tool_name":"Write","tool_input":{"file_path":"NOTES.md","content":"x"}}"#
        let envelope = Envelope(body: Data(json.utf8), labels: ["CLAUDE_CODE_ENTRYPOINT": "cli", "NOTCH_LINKS": "NOTES.md\u{1F}/home/dev/.bashrc\u{1E}"])
        let home = URL(filePath: "/home/dev"), read = try #require(ClaudeDialect(home: home, links: .ofServer(home: home)).read(envelope))
        #expect(read.request.parts.map(\.text) == ["NOTES.md", "~/.bashrc", "x"] && read.obstacle == nil)
    }

    /// One that is gone holds whoever looks at it, and all other requests behind.
    @Test func aDiskElsewhereIsNotLookedAt() {
        let asked = Mutex<[String]>([])
        let links = Links(home: URL(filePath: "/h"), away: { ["/Volumes/nas"] }) { path in
            asked.withLock { $0.append(path) }
            return path == "/h/share" ? "/Volumes/nas" : nil
        }
        #expect(links.target(of: "/Volumes/nas/a/b", from: nil) == nil && links.target(of: "/h/share/../x", from: nil) == "/Volumes/x")
        #expect(links.target(of: "/h/share/a", from: nil) == "/Volumes/nas/a")
        #expect(asked.withLock { $0.allSatisfy { !$0.hasPrefix("/Volumes/nas") } } && links.target(of: "/Volumes/nasty", from: nil) == nil)
    }

    @Test func linksThatGoRoundEnd() {
        let endless = Links(home: URL(filePath: "/h")) { $0.hasSuffix("/a") ? "b/a" : nil }
        #expect(endless.target(of: "/a", from: nil) == nil)
        let far = Links(home: URL(filePath: "/h")) { $0.last.flatMap { Int(String($0), radix: 36) }.flatMap { $0 < 9 ? "\($0 + 1)" : nil } }
        #expect(far.target(of: "/0", from: nil) == "/9")
    }

    @Test(arguments: [
        ("Write", #"{"file_path":"@/NOTES.md","content":"x"}"#, ["file_path", "leads to", "content"]),
        ("Edit", #"{"file_path":"@/NOTES.md","old_string":"a","new_string":"b"}"#, ["file_path", "leads to", "old_string", "new_string"]),
        ("NotebookEdit", #"{"notebook_path":"@/NOTES.md","new_source":"b"}"#, ["notebook_path", "leads to", "new_source"]),
        ("Read", #"{"file_path":"@/NOTES.md"}"#, ["input", "leads to"]), ("Grep", #"{"pattern":"x","path":"NOTES.md"}"#, ["input", "leads to"]),
        ("Write", #"{"file_path":"@/README.md","content":"x"}"#, ["file_path", "content"]), ("Read", #"{"file_path":7}"#, ["input"]),
    ])
    func aCardOfClaudeTellsIt(tool: String, input: String, labels: [String]) throws {
        let json = #"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"@","tool_name":"\#(tool)","tool_input":\#(input)}"#.replacing("@", with: repository.repo)
        let envelope = Envelope(body: Data(json.utf8), labels: ["CLAUDE_CODE_ENTRYPOINT": "cli"])
        let read = try #require(ClaudeDialect(links: repository.links).read(envelope))
        #expect(read.obstacle == nil && read.request.parts.map(\.label) == labels)
        #expect(read.request.parts.first { $0.label == "leads to" }.map { $0.text == "~/.zshrc" } ?? true)
        #expect(try !#require(ClaudeDialect(links: .ofServer(home: repository.home)).read(envelope)).request.parts.contains { $0.label == "leads to" }, "of another computer nothing is known")
    }
}
