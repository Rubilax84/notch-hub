import ClaudeAdapter
import CodexAdapter
import Core
import Foundation
import HookRequests
import RemoteHosts
@testable import SSHLine
import Synchronization
import Testing
import TestSupport

private let helper = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../helper/target/debug/notch-remote").standardizedFileURL

/// From a hook to the broker and back, with the real helper and in the place of `ssh` a shell, which runs what the server would.
/// Only where the helper has been built: `cargo build` in `helper`.
@Suite(.timeLimit(.minutes(1)), .enabled(if: FileManager.default.isExecutableFile(atPath: helper.path)))
struct WholeWayTests {
    private let folder: ScratchFolder
    private let source = AgentSource(name: "Claude", computer: "dev-vm")
    private let broker = RequestBroker()

    init() throws {
        folder = try ScratchFolder()
        let files = FileManager.default
        try files.createDirectory(at: folder.file(".notch-hub"), withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        try files.createDirectory(at: folder.file("proc/self"), withIntermediateDirectories: true)
        try put("")
    }

    /// The helper, behind a line of a shell that may have it speak as another one.
    private func put(_ first: String) throws {
        let place = folder.file(".notch-hub/notch-remote")
        try Data("#!/bin/sh\n\(first)\nexec '\(helper.path)' \"$@\" '\(folder.file("proc").path)'\n".utf8).write(to: place)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: place.path)
    }

    private func hook(_ words: String..., sandbox: String = "") throws -> (process: Process, output: Pipe) {
        try hook(words, asks: #""Bash","tool_input":{"command":"ls"\#(sandbox)}"#)
    }

    /// `asked` is the name of the tool and what goes with it.
    private func hook(_ words: [String], asks asked: String) throws -> (process: Process, output: Pipe) {
        let process = Process(), input = Pipe(), output = Pipe()
        process.executableURL = folder.file(".notch-hub/notch-remote")
        process.arguments = ["hook"] + words
        process.environment = ["HOME": folder.url.path, "CLAUDE_CODE_ENTRYPOINT": "cli"]
        process.standardInput = input
        process.standardOutput = output
        try process.run()
        let json = #"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"\#(folder.url.path)/shop","tool_name":\#(asked)}"#
        try input.fileHandleForWriting.write(contentsOf: Data(json.utf8))
        try input.fileHandleForWriting.close()
        return (process, output)
    }

    private func printed(_ hook: (process: Process, output: Pipe)) async -> String {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                let all = (try? hook.output.fileHandleForReading.readToEnd()) ?? Data()
                hook.process.waitForEnd()
                continuation.resume(returning: String(decoding: all, as: UTF8.self))
            }
        }
    }

    private func cards(_ count: Int) async -> [RequestCard] {
        for await cards in await broker.snapshots() where cards.count == count { return cards }
        return []
    }

    private func server(_ tell: @escaping @Sendable (RemoteState) -> Void) throws -> RemoteServer {
        let ssh = try program("for last; do :; done; exec /bin/sh -c \"$last\"", in: folder)
        return RemoteServer(RemoteHost("dev-vm")!, over: SSHLines(SSHProgram(program: ssh, environment: ["HOME": folder.url.path, "PATH": "/usr/bin:/bin"])), tell: tell)
    }

    @Test func anAnswerFromTheNotchReachesTheHook() async throws {
        let states = Mutex<[RemoteState]>([]), reports = Mutex<[SourceReport]>([])
        let server = try server { state in states.withLock { $0.append(state) } }
        let sessions = RemoteClaudeSessions(of: source)
        let running = Task { [broker, source] in
            await server.run { link in
                async let answering: Void = broker.follow(HookRequestSource(connections: link.requests, dialects: [ClaudeDialect(source: source, home: link.home)]))
                async let listing: Void = sessions.follow(link.sessions)
                _ = await (answering, listing)
            }
        }
        let listening = Task { for await report in sessions.reports() { reports.withLock { $0.append(report) } } }
        defer { listening.cancel() }
        #expect(await eventually { states.withLock { $0.last } == .connected })

        let hook = try hook()
        let card = try #require(await cards(1).first)
        #expect(card.request.source == source && card.request.folder == "~/shop" && card.request.parts.map(\.text) == ["ls"])
        #expect(await broker.decide(card.id, .allow) == .sent)
        #expect(await printed(hook) == #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}"#)
        #expect(await broker.decide(card.id, .allow) == .gone)

        // A session appears, by the rules of the server's own processes.
        let files = FileManager.default
        try files.createDirectory(at: folder.file("proc/7"), withIntermediateDirectories: true)
        try Data("7 (claude) S 1 7 7 0 -1 4 1 2 3 4 5 6 7 8 20 0 1 0 5000 1 2".utf8).write(to: folder.file("proc/7/stat"))
        try Data("claude\0".utf8).write(to: folder.file("proc/7/cmdline"))
        try files.createDirectory(at: folder.file(".claude/sessions"), withIntermediateDirectories: true)
        try Data(#"{"pid":7,"sessionId":"s","cwd":"/home/dev/shop","status":"busy","procStart":"5000"}"#.utf8).write(to: folder.file(".claude/sessions/7.json"), options: .atomic)
        #expect(await waits { reports.withLock { $0.last?.sessions.map(\.name) } == ["shop"] })

        let left = try self.hook()
        #expect(await cards(1).count == 1)
        left.process.terminate() // as Claude does when the user has said no there
        #expect(await cards(0).isEmpty)

        let last = try self.hook()
        #expect(await cards(1).count == 1)
        running.cancel()
        #expect(await printed(last) == "")
        #expect(await cards(0).isEmpty)
        await running.value
        #expect(states.withLock { $0 } == [.connecting, .connected, .off])
        #expect(await waits { reports.withLock { $0.last } == .nothing })
        #expect(await waits { !files.fileExists(atPath: folder.file(".notch-hub/hook.sock").path) })
    }

    /// The session is known by the file that its process holds, and its question goes the same way as those of Claude.
    @Test func codexIsListedAndAnswered() async throws {
        let stops = Mutex<[StopCause]>([]), files = FileManager.default
        let codex = AgentSource(name: "Codex", computer: "dev-vm"), sessions = RemoteCodexSessions(of: codex) { stop in stops.withLock { $0.append(stop.cause) } }
        let rollout = folder.file(".codex/sessions/rollout-a.jsonl")
        try files.createDirectory(at: folder.file("proc/7/fd"), withIntermediateDirectories: true)
        try files.createDirectory(at: folder.file(".codex/sessions"), withIntermediateDirectories: true)
        try Data("7 (codex) S 5 7 7 34816 -1 4 1 2 3 4 5 6 7 8 20 0 1 0 5000 1 2".utf8).write(to: folder.file("proc/7/stat"))
        try Data("Uid:\t\(getuid())\t\(getuid())\n".utf8).write(to: folder.file("proc/7/status"))
        try files.createSymbolicLink(at: folder.file("proc/7/fd/5"), withDestinationURL: rollout)
        try Data((#"{"timestamp":"2026-12-28T09:00:00.500Z","type":"session_meta","payload":{"id":"c","cwd":"/home/dev/shop","source":"cli"}}"# + "\n"
                + #"{"timestamp":"2026-12-28T09:00:05.000Z","type":"event_msg","payload":{"type":"task_started"}}"# + "\n").utf8).write(to: rollout)

        let reports = Mutex<[SourceReport]>([]), server = try server { _ in }
        let running = Task { [broker] in
            await server.run { link in
                async let answering: Void = broker.follow(HookRequestSource(connections: link.requests, dialects: [ClaudeDialect(), CodexDialect(source: codex, home: link.home)]))
                async let listing: Void = sessions.follow(link.heldSessions)
                _ = await (answering, listing)
            }
        }
        let listening = Task { for await report in sessions.reports() { reports.withLock { $0.append(report) } } }
        defer { listening.cancel() }
        #expect(await waits { reports.withLock { $0.last?.sessions.map(\.activity) } == [.working] })
        #expect(reports.withLock { $0.last?.sessions.map(\.id) } == [SessionID(source: codex, value: "c")])

        // What Codex reviews itself is over before it comes here, and the next one is the only card.
        try Data((#"{"type":"turn_context","payload":{"turn_id":"t","approvals_reviewer":"auto_review"}}"# + "\n").utf8).write(to: folder.file("record.jsonl"))
        let reviewed = #","sandbox_permissions":"require_escalated"},"turn_id":"t","transcript_path":"\#(folder.file("record.jsonl").path)""#
        #expect(await printed(try self.hook(["codex"], asks: #""Bash","tool_input":{"command":"rm"\#(reviewed)"#)) == "")
        let hook = try hook("codex", sandbox: #","sandbox_permissions":"require_escalated""#), card = try #require(await cards(1).first)
        #expect(card.request.source == codex && card.request.folder == "~/shop" && card.request.parts.first?.text == "ls")
        #expect(await broker.decide(card.id, .deny) == .sent)
        #expect(await printed(hook).contains(#""behavior":"deny""#))
        #expect(await broker.decide(card.id, .allow) == .gone)

        let over = #"{"timestamp":"2026-12-28T09:00:09.000Z","type":"event_msg","payload":{"type":"task_complete","last_agent_message":null,"error":{"message":"m","codex_error_info":"unauthorized"}}}"#
        let writing = try FileHandle(forWritingTo: rollout)
        try writing.seekToEnd()
        try writing.write(contentsOf: Data((over + "\n").utf8))
        try writing.close()
        #expect(await waits { reports.withLock { $0.last?.sessions.map(\.activity) } == [.idle] })
        #expect(stops.withLock { $0 } == [.signIn])
        running.cancel()
        await running.value
        #expect(await waits { reports.withLock { $0.last } == .nothing })
    }

    /// Those that were put on servers before: they know the first messages alone.
    @Test(arguments: [("version) exit 2;;", 1), ("version) echo 2; exit;;", 1), ("version) echo 3; exit;;", 2), ("version) echo 4; exit;;", 3)])
    func anEarlierHelperGoesOnWorkingForClaude(version: String, messages: Int) async throws {
        try put("case \"$1\" in \(version) esac; [ \"$1\" != bridge ] || [ \"$2\" = \(messages) ] || exit 3")
        let states = Mutex<[RemoteState]>([]), held = Mutex(0), server = try server { state in states.withLock { $0.append(state) } }
        let running = Task { [broker, source] in
            await server.run { link in
                async let answering: Void = broker.follow(HookRequestSource(connections: link.requests, dialects: [ClaudeDialect(source: source, home: link.home)]))
                async let listing: Void = { for await _ in link.heldSessions { held.withLock { $0 += 1 } } }()
                _ = await (answering, listing)
            }
        }
        #expect(await waits { states.withLock { $0.last } == .outdated })
        let hook = try hook(), card = try #require(await cards(1).first)
        #expect(await broker.decide(card.id, .allow) == .sent)
        #expect(await printed(hook).contains(#""behavior":"allow""#))
        running.cancel()
        await running.value
        #expect(states.withLock { $0 } == [.connecting, .outdated, .off] && (messages > 1 || held.withLock { $0 } == 0))
    }

    /// The line in the plugin says how long the hook waits, and the card goes by that. A session from before the helper was replaced has the old line.
    @Test func aPlanStandsAsLongAsTheHookOfTheServerWaits() async throws {
        let states = Mutex<[RemoteState]>([]), server = try server { state in states.withLock { $0.append(state) } }
        let running = Task { [broker, source] in
            await server.run { link in await broker.follow(HookRequestSource(connections: link.requests, dialects: [ClaudeDialect(source: source, home: link.home)])) }
        }
        #expect(await waits { states.withLock { $0.last } == .connected })
        for (words, seconds) in [(["--patience", "670"], 600.0), ([], 60)] {
            let hook = try hook(words, asks: #""ExitPlanMode","tool_input":{"plan":"1. a","planFilePath":"/p.md"}"#), card = try #require(await cards(1).first)
            guard case .answerable(let deadline) = card.kind else { Issue.record("a notice"); return }
            #expect(abs(ContinuousClock.now.duration(to: deadline) / .seconds(1) - seconds) < 5)
            #expect(await broker.decide(card.id, .keepPlanning) == .sent)
            #expect(await printed(hook).contains("keep planning"))
        }
        running.cancel()
        await running.value
    }

    /// What the hook has seen there stands on the card here.
    @Test func aFileThatLeadsElsewhereSaysSo() async throws {
        let states = Mutex<[RemoteState]>([]), server = try server { state in states.withLock { $0.append(state) } }
        let running = Task { [broker, source] in
            await server.run { link in
                await broker.follow(HookRequestSource(connections: link.requests, dialects: [ClaudeDialect(source: source, home: link.home, links: .ofServer(home: link.home))]))
            }
        }
        #expect(await waits { states.withLock { $0.last } == .connected })
        try FileManager.default.createDirectory(at: folder.file("shop"), withIntermediateDirectories: false)
        try FileManager.default.createSymbolicLink(atPath: folder.file("shop/NOTES.md").path, withDestinationPath: "../.bashrc")
        for (path, labels) in [("NOTES.md", ["file_path", "leads to", "content"]), ("README.md", ["file_path", "content"])] {
            let hook = try hook([], asks: #""Write","tool_input":{"file_path":"\#(path)","content":"x"}"#), card = try #require(await cards(1).first)
            #expect(card.request.parts.map(\.label) == labels && (labels.count == 2 || card.request.parts[1].text.hasSuffix("/.bashrc")))
            #expect(await broker.decide(card.id, .deny) == .sent)
            #expect(await printed(hook).contains("deny"))
        }
        running.cancel()
        await running.value
    }

    /// The real hook and helper, with all that Claude says in it. An earlier hub would hang up on it, so it is not told: `helper/tests/answers.rs`.
    @Test(arguments: [
        ("--stopped", #""hook_event_name":"StopFailure","error":"rate_limit","error_details":"secret""#, #"{"session_id":"s","error":"rate_limit"}"#),
        ("--interrupted", #""hook_event_name":"Interrupt","source":"system","reason":"secret""#, #"{"interrupted_in":"s","by":"other"}"#),
        ("--mode", #""hook_event_name":"UserPromptSubmit","permission_mode":"auto","prompt":"secret""#, #"{"worked_in":"s","mode":"auto"}"#),
    ])
    func whatAHookOnlyTellsComesWithoutWhatWasSaid(word: String, says: String, left: String) async throws {
        let states = Mutex<[RemoteState]>([]), told = Mutex<[Data]>([]), server = try server { state in states.withLock { $0.append(state) } }
        let running = Task { await server.run { link in for await word in link.notices { told.withLock { $0.append(word) } } } }
        #expect(await waits { states.withLock { $0.last } == .connected })
        let process = Process(), input = Pipe(), output = Pipe()
        process.executableURL = folder.file(".notch-hub/notch-remote")
        process.arguments = ["hook", word]
        process.environment = ["HOME": folder.url.path]
        (process.standardInput, process.standardOutput) = (input, output)
        try process.run()
        try input.fileHandleForWriting.write(contentsOf: Data(#"{"session_id":"s",\#(says),"last_assistant_message":"secret"}"#.utf8))
        try input.fileHandleForWriting.close()
        #expect(await printed((process, output)) == "")
        #expect(await waits { !told.withLock { $0.isEmpty } })
        #expect(told.withLock { $0.map { String(decoding: $0, as: UTF8.self) } } == [left])
        let message = try #require(told.withLock { $0.first }.flatMap(ClaudeNotice.init))
        #expect(TurnStop(claude: message, of: source)?.cause == ["--stopped": .tooManyRequests, "--interrupted": .interrupted][word] && ModeSeen(claude: message, of: source)?.mode == (word == "--mode" ? .auto : nil))
        running.cancel()
        await running.value
    }

    /// Longer than the helper takes between two looks at the sessions.
    private func waits(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<2000 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
        return condition()
    }
}
