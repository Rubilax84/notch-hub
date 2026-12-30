import ClaudeLink
import CodexLink
import Foundation
import RemoteHosts
@testable import ServerSetup
import SSHLine
import Synchronization
import Testing
import TestSupport

private let built = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../helper/target/debug/notch-remote").standardizedFileURL

private let claudeName = "Claude Code", codexName = "Codex"

/// A server made of a folder: a shell in the place of `ssh` runs there what `ssh` would, with a `claude` that keeps its plugins in a file,
/// and where a test puts it there a `codex` that does so in its own way, as the real one was seen to do on 2026-12-29 (0.180.0).
@Suite(.timeLimit(.minutes(2)))
struct ServerInstallerTests {
    private let home: ScratchHome
    private var place: String { home.url.path + "/" }
    private let host = RemoteHost("dev-vm")!
    private static let laid = ["claude/.claude-plugin/marketplace.json", "claude/plugin/.claude-plugin/plugin.json", "claude/plugin/hooks/hooks.json",
                               "codex/.agents/plugins/marketplace.json", "codex/plugin/.codex-plugin/plugin.json", "codex/plugin/hooks/hooks.json"]

    /// What the helper that comes with the hub lays out.
    private static let newer = "{}"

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
            for f in \(Self.laid.joined(separator: " ")); do mkdir -p "$(dirname "$HOME/.notch-hub/$f")"; echo '\(Self.newer)' > "$HOME/.notch-hub/$f"; done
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

    /// The same. It lists nothing without the name of the catalogue: its server would not answer. What it has it writes into its settings.
    private func codex(at folder: String = "hidden") throws {
        try program("\(folder)/codex", """
            mkdir -p "$HOME/.codex"; cd "$HOME/.codex"
            echo "codex $*" >> "$HOME/log"
            test -n "$CODEX_HOME" && echo "wrong login" >> "$HOME/log"
            grep -qx "codex $2 $3" "$HOME/fails" 2>/dev/null && exit 1
            [ "$2" != list ] || [ "$4 $5" = "--marketplace notch-hub-remote" ] || sleep 60
            case "$2 $3" in
              "list --json") cat "$HOME/codex-says" 2>/dev/null || { if [ -f on ]; then printf '{\\n"installed":[{"pluginId":"notch-hub-remote@notch-hub-remote","version":"1.0.0","enabled":true}],\\n"available":[]}'; else echo '{"installed":[],"available":[]}'; fi; } ;;
              "marketplace add") [ ! -f from ] || [ "$(cat from)" = "$4" ] || exit 1; echo "$4" > from ;;
              "marketplace remove") rm -f from ;;
              "add notch-hub-remote@notch-hub-remote") [ -f from ] || exit 1; touch on; echo '[plugins."notch-hub-remote@notch-hub-remote"]' > config.toml ;;
              "remove notch-hub-remote@notch-hub-remote") rm -f on config.toml ;;
            esac
            """)
    }

    private func installer(login: String = "/bin/sh", sh: String = "/bin/dash", system: String = "Linux aarch64", tools: String = "/usr/bin:/bin", ending: String = "exit $?", limit: Duration = .seconds(60)) throws -> ServerInstaller {
        try? FileManager.default.removeItem(at: home.url.appending(path: "bin/sh"))
        try FileManager.default.createSymbolicLink(at: home.url.appending(path: "bin/sh"), withDestinationURL: URL(filePath: sh))
        try program("ssh", """
            for last; do :; done
            last=$(printf '%s' "$last" | sed 's|:/opt/homebrew/bin:/usr/local/bin||') # the agents of the Mac that the tests run on are not those of this server
            echo 'Last login: never'; echo 'notch-hub'
            HOME='\(home.url.path)' SHELL='\(place)bin/typed' SYSTEM='\(system)' CLAUDE_CONFIG_DIR=/elsewhere CODEX_HOME=/elsewhere PATH='\(place)bin:\(tools)' '\(login)' -c "$last"
            \(ending)
            """)
        let ssh = SSHProgram(program: home.url.appending(path: "ssh"), environment: [:])
        return try #require(ServerInstaller(folder: home.url.appending(path: "machines"), agents: [.claude, .codex], shell: SSHShell(ssh), limit: limit))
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

    @Test func withoutAnAgentNothingIsPut() async throws {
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
    @Test(arguments: [("marketplace", SetUpFailure.plugin([claudeName])), ("install", .plugin([claudeName])), ("list", .plugin([claudeName])), ("broken", .helper)], [false, true])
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

    /// The lines of the newer plugins would say to it what it does not know, and it would ask nobody any more.
    @Test(arguments: ["marketplace", "broken"])
    func anOlderHelperThatStaysHasItsOwnPluginsAgain(step: String) async throws {
        let installer = try installer(), hooks = ".notch-hub/claude/plugin/hooks/hooks.json"
        #expect(await installer.setUp(host) == nil && text(hooks) == "\(Self.newer)\n")
        try program(".notch-hub/notch-remote", #"[ "$1" = catalogue ] && printf older > "$HOME/\#(hooks)"; echo nonsense; echo nonsense >&2"#)
        try home.write(step == "broken" ? "broken" : "fails", step)
        #expect(await installer.setUp(host) != nil)
        #expect(text(hooks) == "older")
    }

    @Test func aPluginThatDoesNotRunIsTakenBack() async throws {
        try home.write("says", #"[{"id":"other@x"}]"#)
        #expect(try await installer().setUp(host) == .plugin([claudeName]))
        #expect(!isThere(".notch-hub") && !isThere("on"))
        // One that the user has switched off was there before and stays.
        try home.write("says", #"[{"id":"notch-hub-remote@notch-hub-remote","scope":"user","enabled":false}]"#)
        #expect(try await installer().setUp(host) == .plugin([claudeName]))
        #expect(isThere(".notch-hub/notch-remote") && isThere("on"))
    }

    /// Taken in, listed, and switched off by some rule there.
    @Test func aNewPluginThatIsSwitchedOffIsTakenBackWithAllTheRest() async throws {
        let off = #"[{"id":"notch-hub-remote@notch-hub-remote","scope":"user","enabled":false}]"#
        try program("bin/claude-list", #"[ -f "$HOME/on" ] && echo '\#(off)' || echo '[]'"#)
        try program("hidden/claude", try #require(text("hidden/claude")).replacing(#"cat "$HOME/says" 2>/dev/null"#, with: "claude-list"))
        #expect(try await installer().setUp(host) == .plugin([claudeName]))
        #expect(!isThere(".notch-hub") && !isThere("on"))
    }

    @Test func aPluginThatClaudeKeepsKeepsItsFiles() async throws {
        let installer = try installer()
        #expect(await installer.setUp(host) == nil)
        for step in ["uninstall", "list"] {
            try home.write("fails", step)
            #expect(await installer.remove(host) == .plugin([claudeName]), "\(step)")
        }
        #expect(isThere(".notch-hub/notch-remote") && ours.contains(Self.laid[0]))
    }

    // MARK: Codex, and both

    private var isWithCodex: Bool { isThere(".codex/on") }

    @Test(arguments: ["/bin/sh", "/bin/csh"], ["/bin/dash", "/bin/bash", "/bin/zsh"])
    func codexAloneIsSetUpAndTakenBack(login: String, sh: String) async throws {
        try FileManager.default.removeItem(at: home.url.appending(path: "hidden/claude"))
        try codex()
        let installer = try installer(login: login, sh: sh)
        #expect(await installer.setUp(host) == nil)
        let list = "codex plugin list --json --marketplace notch-hub-remote"
        #expect(log == [list, "codex plugin marketplace add \(home.url.path)/.notch-hub/codex", "codex plugin add notch-hub-remote@notch-hub-remote", list])
        #expect(isWithCodex && text(".notch-hub/notch-remote") == text("machines/aarch64/notch-remote"))
        #expect(await installer.setUp(host) == nil, "again over what is there")
        #expect(await installer.remove(host) == nil)
        #expect(!isThere(".notch-hub") && !isWithCodex && !isThere(".codex/from"))
        #expect(await installer.remove(host) == nil, "nothing left is what was wanted")
    }

    @Test func bothAreSetUpAndTakenBack() async throws {
        try codex()
        let installer = try installer()
        #expect(await installer.setUp(host) == nil)
        #expect(isThere("on") && isWithCodex && !log.contains("wrong login"))
        #expect(ours.filter { $0.hasSuffix("json") } == Self.laid)
        #expect(await installer.remove(host) == nil)
        #expect(!isThere(".notch-hub") && !isThere("on") && !isWithCodex)
    }

    /// Known from another place, as after the home folder was moved.
    @Test func codexIsLedToThisFolder() async throws {
        try codex()
        try home.write(".codex/from", "/elsewhere")
        #expect(try await installer().setUp(host) == nil)
        #expect(text(".codex/from") == "\(home.url.path)/.notch-hub/codex\n" && isWithCodex)
    }

    /// One that fails is as it was before, and the other works.
    @Test(arguments: [
        ("codex marketplace add", codexName), ("codex add notch-hub-remote@notch-hub-remote", codexName), ("codex list --json", codexName), ("marketplace", claudeName), ("install", claudeName), ("list", claudeName),
    ], [false, true])
    func oneThatFailsLeavesTheOther(step: (command: String, name: String), isAgain: Bool) async throws {
        try codex()
        let installer = try installer(), isCodex = step.name == codexName
        if isAgain {
            #expect(await installer.setUp(host) == nil)
            try home.write(".notch-hub/notch-remote", "older")
        }
        try home.write("fails", step.command)
        #expect(await installer.setUp(host) == .without([step.name]))
        #expect(isWithCodex == (isAgain || !isCodex) && isThere("on") == (isAgain || isCodex))
        #expect(text(".notch-hub/notch-remote") == text("machines/aarch64/notch-remote"))
        #expect(isAgain || !isCodex || !isThere(".codex/from"), "nor does it know the catalogue")
    }

    @Test(arguments: [false, true])
    func whereBothFailWhatWasThereStays(isAgain: Bool) async throws {
        try codex()
        let installer = try installer()
        if isAgain {
            #expect(await installer.setUp(host) == nil)
            try home.write(".notch-hub/notch-remote", "older")
        }
        try home.write("fails", "install\ncodex add notch-hub-remote@notch-hub-remote")
        #expect(await installer.setUp(host) == .plugin([claudeName, codexName]))
        #expect(ours.filter { $0.hasSuffix("json") } == (isAgain ? Self.laid : []), "a plugin that is still in use keeps its files")
        #expect(isThere(".notch-hub") == isAgain && isThere("on") == isAgain && isWithCodex == isAgain && !isThere(".notch-hub/notch-remote.new"))
        #expect(text(".notch-hub/notch-remote") == (isAgain ? "older" : nil))
    }

    /// The new helper cannot be put in its place, as where a folder has its name: what has been taken in for it goes again.
    @Test func whatWasTakenInForAHelperThatIsNotThereGoesAgain() async throws {
        try codex()
        try home.write("bin/mv", "#!/bin/sh\nexit 1\n")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: home.url.appending(path: "bin/mv").path)
        #expect(try await installer().setUp(host) == .helper)
        #expect(!isThere(".notch-hub") && !isThere("on") && !isWithCodex)
    }

    /// Taken in and switched off: only what is new is taken back, and only from that one.
    @Test(arguments: [false, true])
    func onePluginThatDoesNotRunIsTakenBackAlone(isAgain: Bool) async throws {
        try codex()
        let installer = try installer()
        if isAgain { #expect(await installer.setUp(host) == nil) }
        let off = #"{"installed":[{"pluginId":"notch-hub-remote@notch-hub-remote","enabled":false}]}"#
        try program("bin/codex-list", #"[ -f "$HOME/.codex/on" ] && echo '\#(off)' || echo '{"installed":[]}'"#)
        let codex = try #require(text("hidden/codex"))
        try program("hidden/codex", codex.replacing(#"cat "$HOME/codex-says" 2>/dev/null"#, with: #"codex-list"#))
        #expect(await installer.setUp(host) == .without([codexName]))
        #expect(isWithCodex == isAgain && isThere("on") && isThere(".notch-hub/notch-remote"))
    }

    /// When one keeps the plugin its files stay, and the other is as it was before.
    @Test(arguments: [
        ("codex remove notch-hub-remote@notch-hub-remote", codexName), ("codex remove notch-hub-remote@notch-hub-remote\ncodex list --json", codexName), ("uninstall", claudeName), ("list", claudeName),
    ])
    func oneThatKeepsThePluginKeepsAll(step: (command: String, name: String)) async throws {
        try codex()
        let installer = try installer()
        #expect(await installer.setUp(host) == nil)
        try home.write("fails", step.command)
        #expect(await installer.remove(host) == .plugin([step.name]))
        #expect(isThere("on") || step.command == "list", "it was asked, and nobody knows what came of it")
        #expect(isWithCodex)
        #expect(isThere(".notch-hub/notch-remote") && ours.filter { $0.hasSuffix("json") } == Self.laid)
    }

    /// What it has never had it is not given when all of it is to go.
    @Test func whoNeverHadThePluginIsNotGivenItWhenTheOtherKeepsIts() async throws {
        try codex()
        try home.write("fails", "install")
        let installer = try installer()
        #expect(await installer.setUp(host) == .without([claudeName]))
        try home.write("fails", "codex remove notch-hub-remote@notch-hub-remote")
        #expect(await installer.remove(host) == .plugin([codexName]))
        #expect(isWithCodex && !isThere("on"))
    }

    /// It has never had the plugin, and cannot say so. That must not keep the rest from being taken away.
    @Test func aCodexThatKnowsNoPluginsIsInNobodysWay() async throws {
        try codex()
        try home.write("fails", "codex list --json\ncodex marketplace add\ncodex marketplace remove\ncodex add notch-hub-remote@notch-hub-remote")
        try home.write(".codex/config.toml", "model = \"m\"")
        let installer = try installer()
        #expect(await installer.setUp(host) == .without([codexName]))
        #expect(!log.contains { $0.hasPrefix("codex plugin marketplace add") }, "it is not even tried")
        #expect(await installer.remove(host) == nil)
        #expect(!isThere(".notch-hub") && !isThere("on"))
    }

    /// A shell that somebody types in does not heed a polite end, so the one asked for its `PATH` gets the other kind.
    @Test func eachProgramThereHasATimeLimit() async throws {
        try codex()
        try program("bin/timeout", #"echo "$1 $2 $3 $(basename "$4")" >> "$HOME/limits"; shift 3; exec "$@""#)
        #expect(try await installer().setUp(host) == nil)
        let limits = Set(try #require(text("limits")).split(separator: "\n").map(String.init))
        #expect(limits == ["-s KILL 10 typed", "-s TERM 40 claude", "-s TERM 40 codex"])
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
        let other = try #require(ServerInstaller(folder: home.url.appending(path: "machines"), agents: [.claude, .codex], shell: shell))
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

    /// Nothing comes back by a connection that is dead, and the next is another one.
    @Test func looksOnceMoreWhereNothingCameBack() async throws {
        let shell = Deaf(), made = ServerInstaller(folder: home.url.appending(path: "machines"), agents: [.claude], shell: shell), installer = try #require(made)
        #expect(await installer.setUp(host) == .noAgent)
        #expect(shell.limits.withLock { $0 } == [.seconds(60), .seconds(60)], "the look is short")
        let never = Deaf(answers: false), deaf = try #require(ServerInstaller(folder: home.url.appending(path: "machines"), agents: [.claude], shell: never))
        #expect(await deaf.setUp(host) == .tooLong)
        #expect(await deaf.remove(host) == .tooLong)
        #expect(never.limits.withLock { $0 } == [.seconds(60), .seconds(60), .seconds(240)], "twice, and what changes something only once")
    }

    private final class Deaf: RemoteShell {
        let limits = Mutex<[Duration]>([])
        private let answers: Bool
        init(answers: Bool = true) { self.answers = answers }
        func run(_ command: RemoteCommand, on host: RemoteHost, input: Data, within limit: Duration) async -> RemoteAnswer {
            let count = limits.withLock { $0.append(limit); return $0.count }
            return answers && count > 1 ? .said(Data("notch-hub:system=Linux x86_64\n".utf8), .ended(code: 0)) : .givenUp
        }
    }

    /// By then something of ours may be there: that must not look like a server that was never reached.
    @Test(arguments: [nil, .noAnswer, .refused] as [Obstacle?])
    func aConnectionLostAfterTheFirstLookIsBroken(obstacle: Obstacle?) async throws {
        let made = ServerInstaller(folder: home.url.appending(path: "machines"), agents: [.claude, .codex], shell: Lost(obstacle: obstacle)), installer = try #require(made)
        #expect(await installer.setUp(host) == .broken)
    }

    private struct Lost: RemoteShell {
        let obstacle: Obstacle?
        func run(_ command: RemoteCommand, on host: RemoteHost, input: Data, within limit: Duration) async -> RemoteAnswer {
            input.isEmpty ? .said(Data("notch-hub:system=Linux x86_64\nnotch-hub:claude=/bin/claude\n".utf8), .ended(code: 0)) : .said(Data(), .unreached(obstacle))
        }
    }

    /// The words stop before the end, as when somebody ends the shell there: nobody knows how far it came.
    @Test func whatDoesNotSayThatItIsDoneIsNot() async throws {
        let all = Said(words: """
            notch-hub:system=Linux x86_64\nnotch-hub:claude=/bin/claude\nnotch-hub:was=1
            notch-hub:list=[{"id":"notch-hub-remote@notch-hub-remote","scope":"user","enabled":true}]
            """)
        let installer = try #require(ServerInstaller(folder: home.url.appending(path: "machines"), agents: [.claude, .codex], shell: all))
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
        #expect(ServerInstaller(folder: home.url.appending(path: "machines"), agents: [.claude, .codex], shell: Cut(ssh: home.url.appending(path: "ssh"))) == nil)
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
    private static let both = ServerScripts(agents: [.claude, .codex])

    /// Between single quotes these are read by one shell or another in a way of its own.
    @Test(arguments: [both.look.text, both.setUp.text, both.remove.text, both.giveUp.text, RemoteCommand.bridge.text])
    func anyShellHandsThemOn(text: String) throws {
        let script = try #require(text.wholeMatch(of: /exec sh -c '(.*)'/)?.output.1)
        #expect(!script.contains { "'\\!\n".contains($0) } && text.utf8.allSatisfy { $0 < 0x7F })
    }

    @Test func readsOnlyItsOwnLines() {
        let words = ServerWords(Data("system=x\nnotch-hub:\nnotch-hub:system=Linux a=b\r\n-- login: system=y notch-hub:\nnotch-hub:odd\n\u{FF}".utf8))
        #expect(words["system"] == "Linux a=b" && words["odd"] == nil && words.failure(of: []) == nil && !words.isDone)
        #expect(ServerWords(Data("notch-hub:failed=rm\nnotch-hub:done=no".utf8)).failure(of: []) == .unclear)
    }

    @Test func namesThoseThatFailed() {
        func failure(_ kept: String) -> SetUpFailure? { ServerWords(Data("notch-hub:failed=plugin\n\(kept)".utf8)).failure(of: [.claude, .codex]) }
        #expect(failure("") == .plugin(["Claude Code", "Codex"]) && failure("notch-hub:kept=codex\n") == .plugin(["Codex"]))
    }
}

/// The real Codex with a home folder of the test's own, set up as a server is: NOTCH_LIVE_CODEX=<its program> swift test --filter LiveCodexServer
@Suite(.enabled(if: ProcessInfo.processInfo.environment["NOTCH_LIVE_CODEX"]?.hasPrefix("/") == true && FileManager.default.isExecutableFile(atPath: built.path)))
struct LiveCodexServer {
    @Test func isSetUpAndTakenBack() async throws {
        let home = try ScratchHome(), codex = try #require(ProcessInfo.processInfo.environment["NOTCH_LIVE_CODEX"]), files = FileManager.default
        for (path, text) in [
            ("bin/codex", "exec '\(codex)' \"$@\""), ("bin/uname", "echo Linux aarch64"),
            ("ssh", "for last; do :; done\nlast=$(printf '%s' \"$last\" | sed 's|:/opt/homebrew/bin:/usr/local/bin||')\nexec env -i HOME='\(home.url.path)' SHELL=/bin/sh PATH='\(home.url.path)/bin:/usr/bin:/bin' /bin/sh -c \"$last\""),
        ] + ["x86_64", "aarch64", "mac"].map({ ("machines/\($0)/notch-remote", "exec '\(built.path)' \"$@\"") }) {
            try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: home.write(path, "#!/bin/sh\n\(text)\n").path)
        }
        let shell = SSHShell(SSHProgram(program: home.url.appending(path: "ssh"), environment: [:])), host = try #require(RemoteHost("dev-vm"))
        let installer = try #require(ServerInstaller(folder: home.url.appending(path: "machines"), agents: [.claude, .codex], shell: shell))
        #expect(await installer.setUp(host) == nil)
        let settings = home.url.appending(path: ".codex/config.toml")
        #expect(try String(contentsOf: settings, encoding: .utf8).contains("notch-hub-remote"))
        #expect(await installer.setUp(host) == nil)
        #expect(await installer.remove(host) == nil)
        #expect(!files.fileExists(atPath: home.url.appending(path: ".notch-hub").path))
        #expect(try !String(contentsOf: settings, encoding: .utf8).contains("notch-hub-remote"))
    }
}
