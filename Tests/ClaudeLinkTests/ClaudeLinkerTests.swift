import AgentLink
@testable import ClaudeLink
import ClaudeProgram
import Foundation
import Programs
import Testing
import TestSupport

struct PluginListTests {
    private func runs(_ fields: String) -> Bool? {
        PluginList(Data(#"[{"id":"other@x","scope":"user","enabled":true,"version":"1"},{"id":"a@b",\#(fields)}]"#.utf8))?.runs("a@b", version: "1")
    }

    @Test func onlyOneThatIsOnEverywhereAndOfThisVersionRuns() {
        #expect(runs(#""scope":"user","enabled":true,"version":"1""#) == true)
        #expect(runs(#""scope":"user","enabled":true,"version":"0","folderVersion":"1","errors":[]"#) == true) // read in place
        #expect(runs(#""scope":"user","enabled":true,"version":"1","folderVersion":"0""#) == false)
        #expect(runs(#""scope":"user","enabled":true,"version":"0""#) == false)
        #expect(runs(#""scope":"user","enabled":false,"version":"1""#) == false)
        #expect(runs(#""scope":"project","enabled":true,"version":"1""#) == false)
        #expect(runs(#""scope":"user","enabled":true,"version":"1","errors":["cache-miss"]"#) == false)
        #expect(runs(#""version":"1""#) == false)
        #expect(PluginList(Data("Please sign in".utf8)) == nil)
    }
}

/// A `claude` made of a shell script that keeps its plugins in files, as the real one was seen to do on 2026-12-28 (2.1.358).
struct ClaudeLinkerTests {
    private let home: ScratchHome

    init() throws {
        home = try ScratchHome()
        try home.write("hub/.claude-plugin/marketplace.json", "{}")
        try home.write("hub/plugin/.claude-plugin/plugin.json", #"{"version":"2"}"#)
        try home.write(".claude/history.jsonl")
        try home.write(".claude.json", "{}")
        try claude()
    }

    /// `install` puts in what a file `gives` says, else version 2. A command named in `fails` fails.
    private func claude() throws {
        let file = try home.write("bin/claude", """
            #!/bin/sh
            d="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
            echo "$*" >> "$HOME/log"
            grep -qx "$2" "$HOME/fails" 2>/dev/null && exit 1
            case "$2" in
              list) cat "$HOME/says" 2>/dev/null || { if [ -f "$d/on" ]; then echo '[{"id":"notch-hub@notch-hub-local","scope":"user","enabled":true,"version":"'$(cat "$d/on")'"}]'; else echo '[]'; fi; } ;;
              install) [ -f "$d/on" ] || cat "$HOME/gives" > "$d/on" 2>/dev/null || echo 2 > "$d/on" ;;
              update) echo 2 > "$d/on" ;;
              uninstall) rm -f "$d/on" ;;
            esac
            """)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
    }

    private func linker(_ names: [String?] = [nil]) throws -> ClaudeLinker {
        let profiles = names.map { ClaudeProfile(folder: home.url.appending(path: $0.map { ".claude-\($0)" } ?? ".claude"), name: $0) }
        let programs = LocalPrograms(home: home.url, environment: ["PATH": home.url.appending(path: "bin").path], places: [])
        let linker = ClaudeLinker(folder: home.url.appending(path: "hub"), profiles: { profiles }, programs: programs, limit: .seconds(20))
        return try #require(linker)
    }

    private var log: [String] { ((try? String(contentsOf: home.url.appending(path: "log"), encoding: .utf8)) ?? "").split(separator: "\n").map(String.init) }
    private var usual: String { home.url.appending(path: ".claude").path }

    @Test func linksAndUnlinks() async throws {
        let linker = try linker()
        #expect(await linker.logins() == [AgentLogin(id: usual, name: nil, isLinked: false)])
        #expect(await linker.link(usual))
        #expect(await linker.logins().map(\.isLinked) == [true])
        #expect(log == [
            "plugin list --json", "plugin marketplace add \(home.url.appending(path: "hub").path)", "plugin install notch-hub@notch-hub-local",
            "plugin list --json", "plugin list --json",
        ])
        #expect(await linker.unlink(usual))
        #expect(await linker.logins().map(\.isLinked) == [false])
        #expect(log.suffix(4).prefix(2) == ["plugin uninstall notch-hub@notch-hub-local", "plugin marketplace remove notch-hub-local"])
    }

    @Test func anOldCopyIsBroughtUpToDate() async throws {
        try home.write(".claude/on", "1")
        let linker = try linker()
        #expect(await linker.logins() == [AgentLogin(id: usual, name: nil, isLinked: false, isOutdated: true)])
        #expect(await linker.link(usual))
        #expect(log.contains("plugin update notch-hub@notch-hub-local"))
    }

    @Test(arguments: ["marketplace", "install", "list"])
    func whatFailsIsNotLinked(command: String) async throws {
        try home.write("fails", command)
        #expect(try await linker().link(usual) == false)
        #expect(log.contains { $0.hasPrefix("plugin install") } == (command != "marketplace"))
    }

    @Test func whatIsStillThereIsNotUnlinked() async throws {
        try home.write(".claude/on", "2")
        try home.write("fails", "uninstall")
        #expect(try await linker().unlink(usual) == false)
        try home.write("fails", "list")
        #expect(try await linker().unlink(usual) == false) // nobody knows
    }

    @Test func eachLoginIsAskedInItsOwnFolder() async throws {
        try home.write(".claude-work/.claude.json", "{}")
        try home.write(".claude-work/on", "2")
        try home.write(".claude-backup/notes")
        let all = try await linker(["work", "backup", nil]).logins()
        #expect(all.map(\.name) == [nil, "work"] && all.map(\.isLinked) == [false, true]) // the usual first, and none that is not Claude's
        #expect(log.count == 2)
        #expect(try await linker(["work", "backup"]).link(home.url.appending(path: ".claude-backup").path) == false)
        #expect(log.count == 2)
    }

    @Test func aLoginWithoutASessionOfLateIsNotInUse() async throws {
        #expect(try await linker().logins().map(\.isInUse) == [true])
        try FileManager.default.setAttributes([.modificationDate: Date.now - 31 * 86_400], ofItemAtPath: home.url.appending(path: ".claude/history.jsonl").path)
        #expect(try await linker().logins().map(\.isInUse) == [false])
    }

    @Test func aLoginThatDoesNotAnswerIsLeftOut() async throws {
        try home.write("says", "Please sign in")
        #expect(try await linker().logins().isEmpty)
        #expect(try linker().absence() == .silent)
        try FileManager.default.removeItem(at: home.url.appending(path: ".claude.json"))
        #expect(try linker().absence() == .unused)
    }

    /// Where only an alias of their shell leads to it.
    @Test func claudeInItsOwnFolderIsFound() async throws {
        try FileManager.default.createDirectory(at: home.url.appending(path: ".claude/local"), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: home.url.appending(path: "bin/claude"), to: home.url.appending(path: ".claude/local/claude"))
        #expect(try await linker().logins().count == 1)
    }

    @Test func withoutClaudeOrAPluginThereIsNothing() async throws {
        let programs = LocalPrograms(home: home.url, environment: [:], places: []), folder = home.url.appending(path: "hub")
        let profile = ClaudeProfile(folder: home.url.appending(path: ".claude"), name: nil)
        let made = ClaudeLinker(folder: folder, profiles: { [profile] }, programs: programs), linker = try #require(made)
        #expect(await linker.logins().isEmpty && linker.absence() == .missing)
        #expect(await linker.link(usual) == false)
        #expect(await linker.unlink(usual) == false)
        #expect(ClaudeLinker(folder: home.url, profiles: { [] }) == nil)
        try FileManager.default.removeItem(at: folder.appending(path: ".claude-plugin"))
        #expect(ClaudeLinker(folder: folder, profiles: { [] }) == nil)
    }
}

/// The real Claude Code with settings of the test's own: NOTCH_LIVE=<folder of build-app.sh> swift test --filter LiveClaudeLink
@Suite(.enabled(if: ProcessInfo.processInfo.environment["NOTCH_LIVE"]?.hasPrefix("/") == true))
struct LiveClaudeLink {
    @Test func linksAndUnlinks() async throws {
        let home = try ScratchHome(), dist = try #require(ProcessInfo.processInfo.environment["NOTCH_LIVE"])
        try home.write(".claude-test/.claude.json", "{}")
        let profile = ClaudeProfile(folder: home.url.appending(path: ".claude-test"), name: "test")
        let made = ClaudeLinker(folder: URL(filePath: dist), profiles: { [profile] }), linker = try #require(made), began = ContinuousClock.now
        let first = await linker.logins()
        print("PRINT look", began.duration(to: .now))
        #expect(first.map(\.isLinked) == [false])
        #expect(await linker.link(profile.folder.path))
        print("PRINT link", began.duration(to: .now))
        #expect(await linker.logins().map(\.isLinked) == [true])
        #expect(await linker.link(profile.folder.path)) // once more does no harm
        #expect(await linker.unlink(profile.folder.path))
        #expect(await linker.logins().map(\.isLinked) == [false])
    }
}
