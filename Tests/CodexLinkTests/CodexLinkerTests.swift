import AgentLink
@testable import CodexLink
import Foundation
import Programs
import Testing
import TestSupport

/// A `codex` made of a shell script that keeps its plugins in files, as the real one was seen to do on 2026-12-28 (0.180.0).
struct CodexLinkerTests {
    private let home: ScratchHome
    private var hub: String { home.url.appending(path: "hub").path }

    init() throws {
        home = try ScratchHome()
        try home.write("hub/.agents/plugins/marketplace.json", "{}")
        try home.write("hub/plugin/.codex-plugin/plugin.json", #"{"version":"2"}"#)
        try home.write(".codex/x")
        let file = try home.write("bin/codex", """
            #!/bin/sh
            cd "$HOME/.codex"
            echo "$*" >> "$HOME/log"
            grep -qxF "$2 $3" "$HOME/fails" 2>/dev/null && exit 1
            [ "$2" != list ] || [ "$4 $5" = "--marketplace notch-hub-local" ] || sleep 60 # its server does not answer
            case "$2 $3" in
              "list --json") cat "$HOME/says" 2>/dev/null || { [ -f on ] && echo '{"installed":[{"pluginId":"notch-hub@notch-hub-local","version":"'$(cat on)'","enabled":'$(cat enabled 2>/dev/null || echo true)'}]}' || echo '{"installed":[]}'; } ;;
              "marketplace add") [ ! -f from ] || [ "$(cat from)" = "$4" ] || exit 1; echo "$4" > from ;;
              "marketplace remove") rm -f from ;;
              "add notch-hub@notch-hub-local") echo 2 > on ;;
              "remove notch-hub@notch-hub-local") rm -f on ;;
            esac
            """)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
    }

    private func linker() throws -> CodexLinker {
        let made = CodexLinker(folder: URL(filePath: hub), programs: LocalPrograms(home: home.url, environment: ["PATH": home.url.appending(path: "bin").path], places: []), limit: .seconds(20))
        return try #require(made)
    }
    private var log: [String] { ((try? String(contentsOf: home.url.appending(path: "log"), encoding: .utf8)) ?? "").split(separator: "\n").map(String.init) }

    @Test func linksAndUnlinks() async throws {
        let linker = try linker()
        #expect(await linker.logins() == [AgentLogin(id: "codex", name: nil, isLinked: false, isInUse: false)])
        #expect(await linker.link("codex"))
        let list = "plugin list --json --marketplace notch-hub-local"
        #expect(log == [list, "plugin marketplace add \(hub)", "plugin add notch-hub@notch-hub-local", list])
        #expect(await linker.logins().map(\.isLinked) == [true])
        #expect(await linker.unlink("codex"))
        #expect(await linker.logins().map(\.isLinked) == [false])
        #expect(log.contains("plugin marketplace remove notch-hub-local"))
    }

    @Test(arguments: [(0, true), (30, true), (32, false)])
    func isInUseWithASessionOfLate(days: Int, isInUse: Bool) async throws {
        let linker = try linker()
        #expect(await linker.logins().map(\.isInUse) == [false])
        let day = Date.now.addingTimeInterval(-86_400 * Double(days)).formatted(Date.VerbatimFormatStyle(
            format: "\(year: .defaultDigits)/\(month: .twoDigits)/\(day: .twoDigits)", timeZone: .current, calendar: Calendar(identifier: .gregorian)))
        try home.write(".codex/sessions/\(day)/rollout-x.jsonl")
        #expect(await linker.logins().map(\.isInUse) == [isInUse])
    }

    @Test func anOldOneIsNotLinkedAndIsLedToThisFolder() async throws {
        try home.write(".codex/on", "1")
        try home.write(".codex/from", "/elsewhere")
        let linker = try linker()
        #expect(await linker.logins() == [AgentLogin(id: "codex", name: nil, isLinked: false, isOutdated: true, isInUse: false)])
        #expect(await linker.link("codex"))
        #expect(await linker.logins() == [AgentLogin(id: "codex", name: nil, isLinked: true, isInUse: false)])
        #expect(try String(contentsOf: home.url.appending(path: ".codex/from"), encoding: .utf8) == hub + "\n")
        try home.write(".codex/enabled", "false")
        #expect(await linker.logins() == [AgentLogin(id: "codex", name: nil, isLinked: false, isInUse: false)], "switched off is not old")
    }

    @Test(arguments: ["marketplace add", "add notch-hub@notch-hub-local", "list --json"])
    func whatFailsIsNotLinked(command: String) async throws {
        try home.write("fails", command)
        #expect(try await linker().link("codex") == false)
        #expect(log.contains { $0.hasPrefix("plugin add") } == (command != "marketplace add"))
    }

    @Test func whatIsStillThereIsNotUnlinked() async throws {
        try home.write(".codex/on", "2")
        try home.write("fails", "remove notch-hub@notch-hub-local")
        #expect(try await linker().unlink("codex") == false)
        try home.write("fails", "list --json")
        #expect(try await linker().unlink("codex") == false)
        #expect(try await linker().logins().isEmpty)
    }

    @Test func withoutCodexOrAPluginThereIsNothing() async throws {
        try home.write("says", "Please sign in")
        #expect(try await linker().logins().isEmpty)
        #expect(try linker().absence() == .silent)
        let count = log.count
        try FileManager.default.removeItem(at: home.url.appending(path: ".codex"))
        #expect(try await linker().logins().isEmpty)
        #expect(try await linker().link("codex") == false)
        #expect(try linker().absence() == .unused)
        try FileManager.default.removeItem(at: home.url.appending(path: "bin/codex"))
        #expect(try linker().absence() == .missing)
        #expect(log.count == count) // it is not even asked
        #expect(CodexLinker(folder: home.url) == nil)
        try FileManager.default.removeItem(at: URL(filePath: hub).appending(path: ".agents"))
        #expect(CodexLinker(folder: URL(filePath: hub)) == nil)
    }
}

/// The real Codex with a home folder of the test's own: NOTCH_LIVE=<folder of build-app.sh> swift test --filter LiveCodexLink
@Suite(.enabled(if: ProcessInfo.processInfo.environment["NOTCH_LIVE"]?.hasPrefix("/") == true))
struct LiveCodexLink {
    @Test func linksAndUnlinks() async throws {
        let home = try ScratchHome(), dist = try #require(ProcessInfo.processInfo.environment["NOTCH_LIVE"])
        try home.write(".codex/config.toml")
        let made = CodexLinker(folder: URL(filePath: dist).appending(path: "codex"), programs: LocalPrograms(home: home.url)), linker = try #require(made), began = ContinuousClock.now
        #expect(await linker.logins().map(\.isLinked) == [false])
        print("PRINT look", began.duration(to: .now))
        #expect(await linker.link("codex"))
        #expect(await linker.link("codex")) // once more does no harm
        #expect(await linker.logins().map(\.isLinked) == [true])
        #expect(await linker.unlink("codex"))
        #expect(await linker.logins().map(\.isLinked) == [false])
    }
}
