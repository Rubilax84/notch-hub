import Foundation
import RemoteHosts
@testable import SSHLine
import Testing
import TestSupport

@Suite(.timeLimit(.minutes(1)))
struct SSHShellTests {
    private let folder: ScratchFolder
    init() throws { folder = try ScratchFolder() }

    private func ssh(_ text: String) throws -> SSHProgram {
        SSHProgram(program: try program(text, in: folder), environment: ["PATH": "/usr/bin:/bin", "TMPDIR": folder.url.path])
    }

    private func run(_ text: String, input: Data = Data(), within limit: Duration = .seconds(30)) async throws -> RemoteAnswer {
        await SSHShell(try ssh(text)).run(.bridge, on: RemoteHost("dev-vm")!, input: input, within: limit)
    }

    @Test func handsOverAllOfTheInputAndThenItsEnd() async throws {
        #expect(try await run("wc -c | tr -d ' '; exit 7", input: Data(count: 3_000_000)) == .said(Data("3000000\n".utf8), .ended(code: 7)))
        #expect(try await run("cat; echo over") == .said(Data("over\n".utf8), .ended(code: 0)))
        #expect(try await run("exit 255") == .said(Data(), .unreached(nil)))
    }

    @Test func givesUpOnOneThatTakesTooLong() async throws {
        let start = ContinuousClock.now
        #expect(try await run("echo soon; exec sleep 40", within: .milliseconds(300)) == .givenUp)
        #expect(start.duration(to: .now) < .seconds(20))
    }

    @Test func readsNoMoreThanIsReasonable() async throws {
        #expect(try await run("exec yes") == .givenUp)
        let most = SSHShell.mostPrinted
        #expect(try await run("head -c \(most) /dev/zero") == .said(Data(count: most), .ended(code: 0)))
        #expect(try await run("head -c \(most + 1) /dev/zero") == .givenUp)
    }

    @Test func beingCancelledEndsIt() async throws {
        let shell = SSHShell(try ssh("echo $$ > '\(folder.file("id").path)'; exec sleep 40"))
        let running = Task { await shell.run(.bridge, on: RemoteHost("dev-vm")!, input: Data(), within: .seconds(50)) }
        let process = try await startedProcess(), start = ContinuousClock.now
        running.cancel()
        #expect(await running.value == .givenUp)
        #expect(start.duration(to: .now) < .seconds(20))
        #expect(await isOver(process))
    }

    /// A line that is up when the app ends, whoever holds it.
    @Test func allCanBeEndedAtOnce() async throws {
        let ssh = try ssh("echo $$ > '\(folder.file("id").path)'; exec sleep 40"), line = SSHLines(ssh).open(to: RemoteHost("dev-vm")!)
        let process = try await startedProcess()
        ssh.endAll()
        #expect(await isOver(process))
        #expect(await line?.ending() == .unreached(nil))
        ssh.endAll() // nothing is left to end
    }

    @Test func aProgramThatIsNotThereReachesNobody() async {
        let shell = SSHShell(SSHProgram(program: folder.file("nothing"), environment: [:]))
        #expect(await shell.run(.bridge, on: RemoteHost("dev-vm")!, input: Data(), within: .seconds(5)) == .said(Data(), .unreached(nil)))
    }

    private func startedProcess() async throws -> Int32 {
        while true {
            if let text = try? String(contentsOf: folder.file("id"), encoding: .utf8), text.hasSuffix("\n"), let id = Int32(text.dropLast()) { return id }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    private func isOver(_ process: Int32) async -> Bool {
        for _ in 0..<1500 {
            if kill(process, 0) != 0 { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return false
    }
}
