import Foundation
@testable import notch_hook
import Synchronization
import Testing
import TestSupport
@testable import Transport

@Suite(.timeLimit(.minutes(1)))
struct HookRunTests {
    private let scratch: ScratchFolder
    private let folder: SocketFolder

    init() throws {
        scratch = try ScratchFolder()
        folder = SocketFolder(scratch.url)
    }

    /// Runs with `input` on a pipe, while a server answers "yes" to all. Gives the answer and what the server got.
    private func run(input: Data, requirement: String? = nil, environment: [String: String] = [:], agent: String? = nil) async throws -> (answer: Data?, got: [Envelope]) {
        try (requirement ?? ownRequirement()).write(to: scratch.file("requirement.txt"), atomically: true, encoding: .utf8)
        let server = try SocketServer(in: folder)
        let answering = Task {
            var got: [Envelope] = []
            for await event in server.events {
                guard case .received(let connection, let payload) = event else { continue }
                got.append(try Envelope(decoding: payload))
                _ = await connection.reply(Data("yes".utf8))
            }
            return got
        }
        let pipe = Pipe()
        Thread.detachNewThread {
            _ = fcntl(pipe.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
            try? pipe.fileHandleForWriting.write(contentsOf: input)
            try? pipe.fileHandleForWriting.close()
        }
        let hook = HookRun(folder: folder, requirementFile: scratch.file("requirement.txt"), environment: environment, agent: agent)
        let answer = await withCheckedContinuation { continuation in
            Thread.detachNewThread { continuation.resume(returning: hook.answer(to: pipe.fileHandleForReading.fileDescriptor)) }
        }
        try? pipe.fileHandleForReading.close()
        server.stop()
        return (answer, try await answering.value)
    }

    @Test func sendsTheInputAsItIsAndTwoVariables() async throws {
        let input = Data("{\"a\": 1}\n\u{0}".utf8)
        let environment = ["CLAUDE_CONFIG_DIR": "/x", "CLAUDE_CODE_ENTRYPOINT": "cli", "ANTHROPIC_API_KEY": "secret", "PATH": "/bin"]
        let result = try await run(input: input, environment: environment)
        #expect(result.answer == Data("yes".utf8))
        #expect(result.got == [Envelope(body: input, labels: ["CLAUDE_CONFIG_DIR": "/x", "CLAUDE_CODE_ENTRYPOINT": "cli"])])
    }

    /// It comes from the command line alone: a project could set the variable.
    @Test(arguments: [nil, "codex"])
    func tellsWhoAsks(agent: String?) async throws {
        let labels = try await run(input: Data("{}".utf8), environment: ["NOTCH_AGENT": "forged"], agent: agent).got.map(\.labels)
        #expect(labels == [agent.map { ["NOTCH_AGENT": $0] } ?? [:]])
    }

    @Test func leavesOutAVariableThatIsNotSet() async throws {
        #expect(try await run(input: Data("{}".utf8)).got.map(\.labels) == [[:]])
    }

    @Test func aLargeInputGoesThroughWhole() async throws {
        let input = Data(repeating: 32, count: HookRun.inputLimit - 1000)
        #expect(try await run(input: input).got.map(\.body) == [input])
    }

    @Test(arguments: [0, HookRun.inputLimit, HookRun.inputLimit + 1, HookRun.inputLimit + 200_000])
    func nothingOrTooMuchIsNotAskedAbout(size: Int) async throws {
        let result = try await run(input: Data(repeating: 32, count: size))
        #expect(result.answer == nil && result.got.isEmpty)
    }

    @Test(arguments: [foreignRequirement, "", "nonsense"])
    func anAppThatIsNotProvenGetsNothing(requirement: String) async throws {
        let result = try await run(input: Data("{}".utf8), requirement: requirement)
        #expect(result.answer == nil && result.got.isEmpty)
    }

    @Test func anInputThatCannotBeReadIsNotAskedAbout() async throws {
        try ownRequirement().write(to: scratch.file("requirement.txt"), atomically: true, encoding: .utf8)
        let server = try SocketServer(in: folder)
        let hook = HookRun(
            folder: folder, requirementFile: scratch.file("requirement.txt"), environment: [:],
            limits: .init(acknowledgement: .milliseconds(300), reply: .milliseconds(50))
        )
        #expect(hook.answer(to: -1) == nil)
        server.stop()
        for await event in server.events { Issue.record("told of \(event)") }
    }
}

/// The built helper as Claude runs it: a process of its own, with pipes for its input and output.
@Suite(.timeLimit(.minutes(1)))
struct HelperTests {
    private let scratch: ScratchFolder
    private let folder: SocketFolder
    private let request = Data(#"{"hook_event_name":"PermissionRequest"}"#.utf8)

    init() throws {
        scratch = try ScratchFolder()
        folder = SocketFolder(scratch.url)
    }

    private func expectSilence(_ helper: HelperRun) async {
        let result = await helper.result()
        #expect(result.printed.isEmpty && result.complained.isEmpty)
        #expect(result.status == 0 && !result.wasKilled)
    }

    @Test func printsExactlyWhatTheAppSays() async throws {
        let server = try SocketServer(in: folder)
        defer { server.stop() }
        let said = Data("{\"x\":\"\u{E9}\"}".utf8)
        let helper = try HelperRun(in: scratch, requirement: ownRequirement(), environment: ["CLAUDE_CONFIG_DIR": "/x"])
        helper.send(request)
        var events = server.events.makeAsyncIterator()
        guard case .received(let connection, let payload) = await events.next() else { Issue.record("no request"); return }
        #expect(try Envelope(decoding: payload) == Envelope(body: request, labels: ["CLAUDE_CONFIG_DIR": "/x"]))
        #expect(await connection.reply(said) == .complete)
        let result = await helper.result()
        #expect(result.printed == said && result.complained.isEmpty)
        #expect(result.status == 0 && !result.wasKilled)
    }

    @Test func printsNothingWhenTheAppHangsUp() async throws {
        let server = try SocketServer(in: folder)
        defer { server.stop() }
        let helper = try HelperRun(in: scratch, requirement: ownRequirement())
        helper.send(request)
        var events = server.events.makeAsyncIterator()
        guard case .received(let connection, _) = await events.next() else { Issue.record("no request"); return }
        connection.close()
        await expectSilence(helper)
    }

    @Test(arguments: [foreignRequirement, nil])
    func tellsNothingToAnAppItCannotProve(requirement: String?) async throws {
        let server = try SocketServer(in: folder)
        let helper = try HelperRun(in: scratch, requirement: requirement)
        helper.send(request)
        await expectSilence(helper)
        server.stop()
        for await event in server.events { Issue.record("told of \(event)") }
    }

    @Test func printsNothingWithoutAnApp() async throws {
        let helper = try HelperRun(in: scratch, requirement: ownRequirement())
        helper.send(request)
        await expectSilence(helper)
    }

    @Test(arguments: [SIGTERM, SIGINT, SIGHUP])
    func stopsAtOnceWhenClaudeIsAnsweredElsewhere(signal: Int32) async throws {
        let server = try SocketServer(in: folder)
        defer { server.stop() }
        let helper = try HelperRun(in: scratch, requirement: ownRequirement())
        helper.send(request)
        var events = server.events.makeAsyncIterator()
        guard case .received(let connection, _) = await events.next() else { Issue.record("no request"); return }
        kill(helper.process.processIdentifier, signal)
        guard case .closed(connection.id) = await events.next() else { Issue.record("no end"); return }
        #expect(await connection.reply(Data("late".utf8)) == .nothing)
        await expectSilence(helper)
    }

    @Test func stopsWhileItStillReads() async throws {
        let helper = try HelperRun(in: scratch, requirement: ownRequirement())
        // More than a pipe holds: once it is written, the helper is reading.
        try helper.input.fileHandleForWriting.write(contentsOf: Data(count: 200_000))
        helper.process.terminate()
        await expectSilence(helper)
    }

    // MARK: A server in another process, `nc`, which is Apple's and proves itself by a certificate

    private static let certificate = #"identifier "com.apple.nc" and anchor apple"#
    private static let acknowledgement = Data([1, 2, 0, 0, 0, 0])

    /// Listens, takes one client and says what is written to `input`.
    private func otherServer() async throws -> (process: Process, input: Pipe, output: Pipe) {
        let process = Process(), input = Pipe(), output = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/nc")
        process.arguments = ["-l", "-U", folder.socketPath]
        process.standardInput = input
        process.standardOutput = output
        try process.run()
        #expect(await eventually { FileManager.default.fileExists(atPath: folder.socketPath) })
        return (process, input, output)
    }

    @Test func anotherRequirementIsAllThatACertificateTakes() async throws {
        let server = try await otherServer()
        defer { server.process.terminate() }
        let helper = try HelperRun(in: scratch, requirement: Self.certificate)
        try server.input.fileHandleForWriting.write(contentsOf: Self.acknowledgement + Frame(.reply, Data("yes".utf8)).bytes)
        helper.send(request)
        let result = await helper.result()
        #expect(result.printed == Data("yes".utf8) && result.status == 0)
        server.process.terminate()
        #expect(try server.output.fileHandleForReading.readToEnd()?.contains(request) == true)
    }

    @Test func aFrozenProcessIsGivenUp() async throws {
        let server = try await otherServer()
        kill(server.process.processIdentifier, SIGSTOP)
        defer { kill(server.process.processIdentifier, SIGKILL) }
        let helper = try HelperRun(in: scratch, requirement: Self.certificate)
        helper.send(request)
        await expectSilence(helper)
    }

    @Test func aProcessKilledWhileItIsWaitedForIsGivenUp() async throws {
        let server = try await otherServer()
        defer { kill(server.process.processIdentifier, SIGKILL) }
        let helper = try HelperRun(in: scratch, requirement: Self.certificate)
        try server.input.fileHandleForWriting.write(contentsOf: Self.acknowledgement)
        helper.send(request)
        // It has the request by now, and the helper its acknowledgement or nearly.
        #expect(try server.output.fileHandleForReading.read(upToCount: 1) == Data([1]))
        try await Task.sleep(for: .milliseconds(50))
        #expect(helper.process.isRunning)
        kill(server.process.processIdentifier, SIGKILL)
        await expectSilence(helper)
    }
}
