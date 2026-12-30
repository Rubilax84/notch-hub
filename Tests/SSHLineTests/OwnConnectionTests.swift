import Foundation
import RemoteHosts
@testable import SSHLine
import Testing
import TestSupport

/// When `ssh` is to leave a connection alone that the user has open.
@Suite(.timeLimit(.minutes(1)))
struct OwnConnectionTests {
    private let folder: ScratchFolder
    private let host = RemoteHost("dev-vm")!
    init() throws { folder = try ScratchFolder() }

    /// Says whether it was told to go by itself, and then does what the test says.
    private func ssh(_ then: String = "exec sleep 40") throws -> SSHProgram {
        SSHProgram(program: try program("case \"$*\" in *ControlPath=none*) echo alone;; *) echo usual;; esac\n\(then)", in: folder), environment: ["PATH": "/usr/bin:/bin"])
    }

    private func way(_ ssh: SSHProgram, to host: RemoteHost? = nil, _ then: (any RemoteLine) async -> Void = { $0.end() }) async throws -> String {
        let line = try #require(SSHLines(ssh).open(to: host ?? self.host)), said = await line.read()
        await then(line)
        return String(decoding: said ?? Data(), as: UTF8.self).trimmingCharacters(in: .newlines)
    }

    @Test func afterSilenceItGoesByItselfAndAfterAnotherAsBefore() async throws {
        let ssh = try ssh()
        #expect(try await way(ssh) == "usual")
        #expect(try await way(ssh) { $0.giveUp() } == "usual", "one that was only ended says nothing")
        #expect(try await way(ssh, to: RemoteHost("build-vm")!) == "usual", "it is about one server")
        #expect(try await way(ssh) == "alone")
        #expect(try await way(ssh) { $0.giveUp() } == "alone", "and it stays so")
        #expect(try await way(ssh) == "usual")
    }

    /// Whoever has to type a password has one open for that.
    @Test(arguments: [("Permission denied (password).", "usual"), ("ssh: connect to host dev-vm port 22: Operation timed out", "alone")])
    func whereItIsNotLetInAloneItGoesAsBefore(complaint: String, next: String) async throws {
        let ssh = try ssh("case \"$*\" in *ControlPath=none*) echo '\(complaint)' >&2; exit 255;; esac; exec sleep 40")
        #expect(try await way(ssh) { $0.giveUp() } == "usual")
        #expect(try await way(ssh) { _ = await $0.ending() } == "alone")
        #expect(try await way(ssh) == next)
    }

    @Test func aCommandThatIsNotAnsweredInTimeCounts() async throws {
        let ssh = try ssh()
        #expect(await SSHShell(ssh).run(.bridge, on: host, input: Data(), within: .milliseconds(200)) == .givenUp)
        #expect(try await way(ssh) == "alone")
    }
}
