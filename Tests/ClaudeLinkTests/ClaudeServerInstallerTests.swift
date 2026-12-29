@testable import ClaudeLink
import Foundation
import RemoteHosts
import SSHLine
import Testing
import TestSupport

private let built = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../helper/target/debug/notch-remote").standardizedFileURL

/// A server made of a folder: a shell in the place of `ssh` runs there what `ssh` would, with a `claude` that keeps its plugins in a file.
@Suite(.timeLimit(.minutes(2)))
struct ClaudeServerInstallerTests {
    private let home: ScratchHome
    private var place: String { home.url.path + "/" }
    private let host = RemoteHost("dev-vm")!
    private static let laid = ["claude/.claude-plugin/marketplace.json", "claude/plugin/.claude-plugin/plugin.json", "claude/plugin/hooks/hooks.json"]

    init() throws {
        home = try ScratchHome()
        try program("bin/uname", "echo $SYSTEM")
        // Known only to the shell that somebody types in, which greets everybody.
        try program("bin/typed", "echo 'Welcome to dev-vm!'; echo PATH=\(place)hidden:\(place)bin:/usr/bin:/bin")
        try claude(at: "hidden")
        try home.write("machines/x86_64/notch-remote", "another kind")
        try helper("aarch64")
        try helper("mac")
    }

    private func helper(_ machine: String) throws {
        try program("machines/\(machine)/notch-remote", """
            # for \(machine)
            [ "$1" = catalogue ] || exit 2
            test -e "$HOME/broken" && exit 4
            for f in \(Self.laid.joined(separator: " ")); do mkdir -p "$(dirname "$HOME/.notch-hub/$f")"; echo '{}' > "$HOME/.notch-hub/$f"; done
            """)
    }

    private func program(_ path: String, _ text: String) throws {
        let file = try home.write(path, "#!/bin/sh\n\(text)\n")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
    }

    /// A command named in `fails` fails. What it says of itself is what a file `says` holds, if there is one.
    private func claude(at folder: String) throws {
        try program("\(folder)/claude", """
            echo "$*" >> "$HOME/log"
            test -n "$CLAUDE_CONFIG_DIR" && echo "wrong login" >> "$HOME/log"
            grep -qx "$2" "$HOME/fails" 2>/dev/null && exit 1
            case "$2" in
              list) cat "$HOME/says" 2>/dev/null || { if [ -f "$HOME/on" ]; then printf '[\\n{"id":"notch-hub-remote@notch-hub-remote","scope":"user","enabled":true,"note":"a\\\\nb"}\\n]'; else echo '[]'; fi; } ;;
              install) touch "$HOME/on" ;;
              uninstall) rm -f "$HOME/on" ;;
            esac
            """)
    }

    private func installer(login: String = "/bin/sh", sh: String = "/bin/dash", system: String = "Linux aarch64", tools: String = "/usr/bin:/bin", ending: String = "exit $?", limit: Duration = .seconds(60)) throws -> ClaudeServerInstaller {
        try? FileManager.default.removeItem(at: home.url.appending(path: "bin/sh"))
        try FileManager.default.createSymbolicLink(at: home.url.appending(path: "bin/sh"), withDestinationURL: URL(filePath: sh))
        try program("ssh", """
            for last; do :; done
            echo 'Last login: never'; echo 'notch-hub'
            HOME='\(home.url.path)' SHELL='\(place)bin/typed' SYSTEM='\(system)' CLAUDE_CONFIG_DIR=/elsewhere PATH='\(place)bin:\(tools)' '\(login)' -c "$last"
            \(ending)
            """)
        let ssh = SSHProgram(program: home.url.appending(path: "ssh"), environment: [:])
        return try #require(ClaudeServerInstaller(folder: home.url.appending(path: "machines"), shell: SSHShell(ssh), limit: limit))
    }

    private var log: [String] { ((try? String(contentsOf: home.url.appending(path: "log"), encoding: .utf8)) ?? "").split(separator: "\n").map(String.init) }
    private func isThere(_ path: String) -> Bool { FileManager.default.fileExists(atPath: home.url.appending(path: path).path) }
    private func text(_ path: String) -> String? { try? String(contentsOf: home.url.appending(path: path), encoding: .utf8) }
    private func mode(_ path: String) -> Int? { (try? FileManager.default.attributesOfItem(atPath: home.url.appending(path: path).path))?[.posixPermissions] as? Int }
    private var ours: [String] { ((try? FileManager.default.subpathsOfDirectory(atPath: home.url.appending(path: ".notch-hub").path)) ?? []).sorted() }

    /// Whatever shell the user has there, and whatever `sh` is.
    @Test(arguments: ["/bin/sh", "/bin/zsh", "/bin/csh", "/bin/ksh"], ["/bin/dash", "/bin/bash"])
    func setsUpAndTakesBack(login: String, sh: String) async throws {
        let installer = try installer(login: login, sh: sh)
        #expect(await installer.setUp(host) == nil)
        #expect(text(".notch-hub/notch-remote") == text("machines/aarch64/notch-remote"))
        #expect(mode(".notch-hub") == 0o700 && mode(".notch-hub/notch-remote") == 0o700)
        #expect(ours.filter { $0.hasSuffix("json") } == Self.laid && !isThere(".notch-hub/notch-remote.new"))
        #expect(log == [
            "plugin list --json", "plugin marketplace add \(home.url.path)/.notch-hub/claude", "plugin install notch-hub-remote@notch-hub-remote",
            "plugin update notch-hub-remote@notch-hub-remote", "plugin list --json",
        ])
        #expect(await installer.setUp(host) == nil, "again over what is there")

        try home.write(".notch-hub/hook.sock")
        try home.write(".notch-hub/hook-01ab23cd.sock")
        #expect(await installer.remove(host) == nil)
        #expect(!isThere(".notch-hub") && !isThere("on"))
        #expect(log.suffix(3) == ["plugin uninstall notch-hub-remote@notch-hub-remote", "plugin marketplace remove notch-hub-remote", "plugin list --json"])
        #expect(await installer.remove(host) == nil, "nothing left is what was wanted")
    }

    @Test func takesAwayOnlyWhatIsOurs() async throws {
        let installer = try installer()
        #expect(await installer.setUp(host) == nil)
        let strangers = ["notes", "hook-notes.sock", "hook-01ab23cd.sock.old", "claude/plugin/more"]
        for name in strangers { try home.write(".notch-hub/\(name)") }
        #expect(await installer.remove(host) == nil)
        #expect(ours == ["claude", "claude/plugin"] + strangers.sorted { $0 < $1 }.filter { $0.hasPrefix("claude") } + ["hook-01ab23cd.sock.old", "hook-notes.sock", "notes"])
    }

    @Test(arguments: [
        ("FreeBSD arm64", SetUpFailure.unknownSystem), ("Lin x86_64", .unknownSystem), ("Linux riscv64", .unknownMachine), ("Darwin ppc", .unknownMachine), ("Linux", .unclear), ("", .unclear),
    ])
    func whereItCannotRunNothingIsPut(system: String, failure: SetUpFailure) async throws {
        #expect(try await installer(system: system).setUp(host) == failure)
        #expect(!isThere(".notch-hub") && log.isEmpty)
    }

    @Test(arguments: [("Linux aarch64", "aarch64"), ("Linux arm64", "aarch64"), ("Darwin arm64", "mac"), ("Darwin x86_64", "mac")])
    func eachSystemGetsItsOwnHelper(system: String, machine: String) async throws {
        #expect(try await installer(system: system).setUp(host) == nil)
        let there = try #require(text(".notch-hub/notch-remote"))
        #expect(there == text("machines/\(machine)/notch-remote") && there.contains("# for \(machine)\n"))
    }

    @Test func withoutClaudeNothingIsPut() async throws {
        try FileManager.default.removeItem(at: home.url.appending(path: "hidden"))
        let installer = try installer()
        #expect(await installer.setUp(host) == .noAgent)
        #expect(!isThere(".notch-hub"))
        // Its own installers put it where no shell may look.
        for place in [".local/bin", ".claude/local"] {
            try claude(at: place)
            #expect(await installer.setUp(host) == nil, "\(place)")
            #expect(await installer.remove(host) == nil)
            try FileManager.default.removeItem(at: home.url.appending(path: "\(place)/claude"))
        }
        // It may have been taken away since: what is ours goes all the same.
        try home.write(".notch-hub/notch-remote")
        #expect(await installer.remove(host) == nil && !isThere(".notch-hub"))
    }

    /// Each step may fail, and what was there before is there again.
    @Test(arguments: [("marketplace", SetUpFailure.plugin), ("install", .plugin), ("list", .plugin), ("broken", .helper)], [false, true])
    func aStepThatFailsLeavesWhatWasThere(step: (name: String, failure: SetUpFailure), isAgain: Bool) async throws {
        let installer = try installer()
        if isAgain {
            #expect(await installer.setUp(host) == nil)
            try home.write(".notch-hub/notch-remote", "older")
        }
        try home.write(step.name == "broken" ? "broken" : "fails", step.name)
        #expect(await installer.setUp(host) == step.failure)
        #expect(!isThere(".notch-hub/notch-remote.new"))
        #expect(isThere(".notch-hub") == isAgain && isThere("on") == isAgain)
        #expect(text(".notch-hub/notch-remote") == (isAgain ? "older" : nil))
    }

    @Test func aPluginThatDoesNotRunIsTakenBack() async throws {
        try home.write("says", #"[{"id":"other@x"}]"#)
        #expect(try await installer().setUp(host) == .plugin)
        #expect(!isThere(".notch-hub") && !isThere("on"))
        // One that the user has switched off was there before and stays.
        try home.write("says", #"[{"id":"notch-hub-remote@notch-hub-remote","scope":"user","enabled":false}]"#)
        #expect(try await installer().setUp(host) == .plugin)
        #expect(isThere(".notch-hub/notch-remote") && isThere("on"))
    }

    @Test func aPluginThatClaudeKeepsKeepsItsFiles() async throws {
        let installer = try installer()
        #expect(await installer.setUp(host) == nil)
        for step in ["uninstall", "list"] {
            try home.write("fails", step)
            #expect(await installer.remove(host) == .plugin, "\(step)")
        }
        #expect(isThere(".notch-hub/notch-remote") && ours.contains(Self.laid[0]))
    }

    /// A shell that somebody types in does not heed a polite end, so the one asked for its `PATH` gets the other kind.
    @Test func eachProgramThereHasATimeLimit() async throws {
        try program("bin/timeout", #"echo "$1 $2 $3 $(basename "$4")" >> "$HOME/limits"; shift 3; exec "$@""#)
        #expect(try await installer().setUp(host) == nil)
        let limits = Set(try #require(text("limits")).split(separator: "\n").map(String.init))
        #expect(limits == ["-s KILL 10 typed", "-s TERM 40 claude"])
    }

    /// As on a Mac before macOS 27. What the shell has started holds its output open, and has to end with it.
    @Test func withoutTimeoutPerlKeepsTheLimit() async throws {
        try FileManager.default.createDirectory(at: home.url.appending(path: "few"), withIntermediateDirectories: true)
        for tool in ["sed", "tail", "tr", "wc", "cat", "mkdir", "chmod", "grep", "rm", "rmdir", "mv", "perl", "dirname", "touch", "sleep"] {
            let real = try #require(["/bin/", "/usr/bin/"].map { $0 + tool }.first(where: FileManager.default.isExecutableFile))
            try FileManager.default.createSymbolicLink(atPath: "\(place)few/\(tool)", withDestinationPath: real)
        }
        try program("bin/typed", "echo $$ > \"$HOME/typed\"; sleep 300; echo PATH=/never")
        try claude(at: ".local/bin")
        let installer = try installer(tools: "\(place)few"), start = ContinuousClock.now
        #expect(await installer.setUp(host) == nil)
        let took = ContinuousClock.now - start
        #expect(took > .seconds(15) && took < .seconds(60), "ten seconds each time it is asked")
        let group = try #require(text("typed").flatMap { Int32($0.trimmingCharacters(in: .whitespacesAndNewlines)) })
        #expect(kill(-group, 0) == -1 && errno == ESRCH, "nothing of it is left")
    }

    @Test func aFolderThatIsALinkIsNotOurs() async throws {
        try home.write("elsewhere/notch-remote", "somebody's")
        try FileManager.default.createSymbolicLink(at: home.url.appending(path: ".notch-hub"), withDestinationURL: home.url.appending(path: "elsewhere"))
        let installer = try installer()
        #expect(await installer.setUp(host) == .folder)
        #expect(await installer.remove(host) == .folder)
        #expect(text("elsewhere/notch-remote") == "somebody's" && isThere(".notch-hub"))
    }

    /// The connection breaks in the middle of the helper: half of it must not take the place of a whole one.
    @Test func aHelperThatDoesNotArriveWholeIsNotTaken() async throws {
        let installer = try installer(), shell = Cut(ssh: home.url.appending(path: "ssh"))
        #expect(await installer.setUp(host) == nil)
        let before = text(".notch-hub/notch-remote")
        let other = try #require(ClaudeServerInstaller(folder: home.url.appending(path: "machines"), shell: shell))
        #expect(await other.setUp(host) == .helper)
        #expect(text(".notch-hub/notch-remote") == before && !isThere(".notch-hub/notch-remote.new"))
    }

    private struct Cut: RemoteShell {
        let ssh: URL
        func run(_ command: RemoteCommand, on host: RemoteHost, input: Data, within limit: Duration) async -> RemoteAnswer {
            await SSHShell(SSHProgram(program: ssh, environment: [:])).run(command, on: host, input: input.isEmpty ? input : input.dropLast(3), within: limit)
        }
    }

    @Test func whatCannotBeReachedOrTakesTooLongSaysSo() async throws {
        #expect(try await installer(ending: "exit 255").setUp(host) == .unreachable(nil))
        #expect(try await installer(ending: "exit 255").remove(host) == .unreachable(nil))
        #expect(try await installer(ending: "echo 'Host key verification failed.' >&2; exit 255").setUp(host) == .unreachable(.unknownKey))
        #expect(try await installer(ending: "exec sleep 30", limit: .seconds(2)).setUp(host) == .tooLong)
        #expect(!isThere(".notch-hub"))
    }

    /// The words stop before the end, as when somebody ends the shell there: nobody knows how far it came.
    @Test func whatDoesNotSayThatItIsDoneIsNot() async throws {
        let all = Said(words: """
            notch-hub:system=Linux x86_64\nnotch-hub:claude=/bin/claude\nnotch-hub:was=1
            notch-hub:list=[{"id":"notch-hub-remote@notch-hub-remote","scope":"user","enabled":true}]
            """)
        let installer = try #require(ClaudeServerInstaller(folder: home.url.appending(path: "machines"), shell: all))
        #expect(await installer.setUp(host) == .unclear)
        #expect(await installer.remove(host) == .unclear)
    }

    private struct Said: RemoteShell {
        let words: String
        func run(_ command: RemoteCommand, on host: RemoteHost, input: Data, within limit: Duration) async -> RemoteAnswer { .said(Data(words.utf8), .ended(code: 0)) }
    }

    @Test(arguments: ["x86_64", "aarch64", "mac"])
    func withoutAllHelpersThereIsNoInstaller(missing: String) throws {
        try FileManager.default.removeItem(at: home.url.appending(path: "machines/\(missing)"))
        #expect(ClaudeServerInstaller(folder: home.url.appending(path: "machines"), shell: Cut(ssh: home.url.appending(path: "ssh"))) == nil)
    }

    /// The scripts take away by name what the helper lays out: both have to know the same names.
    @Test(.enabled(if: FileManager.default.isExecutableFile(atPath: built.path)))
    func knowsAllThatTheRealHelperLaysOut() async throws {
        try home.write("proc/self/x")
        try program("machines/aarch64/notch-remote", "exec '\(built.path)' \"$@\" '\(place)proc'")
        let installer = try installer()
        #expect(await installer.setUp(host) == nil)
        #expect(ours.filter { $0.hasSuffix("json") } == Self.laid)
        #expect(await installer.remove(host) == nil && !isThere(".notch-hub"))
    }
}

struct ServerScriptsTests {
    /// Between single quotes these are read by one shell or another in a way of its own.
    @Test(arguments: [ServerScripts.look.text, ServerScripts.setUp.text, ServerScripts.remove.text, RemoteCommand.bridge.text])
    func anyShellHandsThemOn(text: String) throws {
        let script = try #require(text.wholeMatch(of: /exec sh -c '(.*)'/)?.output.1)
        #expect(!script.contains { "'\\!\n".contains($0) } && text.utf8.allSatisfy { $0 < 0x7F })
    }

    @Test func readsOnlyItsOwnLines() {
        let words = ServerWords(Data("system=x\nnotch-hub:\nnotch-hub:system=Linux a=b\r\n-- login: system=y notch-hub:\nnotch-hub:odd\n\u{FF}".utf8))
        #expect(words["system"] == "Linux a=b" && words["odd"] == nil && words.failure == nil && !words.isDone)
        #expect(ServerWords(Data("notch-hub:failed=rm\nnotch-hub:done=no".utf8)).failure == .unclear)
    }
}
