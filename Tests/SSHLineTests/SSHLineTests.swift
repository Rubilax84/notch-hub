import Foundation
import RemoteHosts
@testable import SSHLine
import Testing
import TestSupport
import Transport

/// A program written for a test, in the place of `ssh`. No test reaches for the network.
func program(_ text: String, in folder: ScratchFolder) throws -> URL {
    let file = folder.file("ssh")
    try Data("#!/bin/sh\n\(text)\n".utf8).write(to: file)
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
    return file
}

struct SSHCommandTests {
    @Test func saysAllThatIsAgreed() {
        #expect(SSHCommand(RemoteHost("dev@dev-vm")!, .bridge).arguments == [
            "-T", "-o", "BatchMode=yes", "-o", "ConnectTimeout=15", "-o", "ServerAliveInterval=15", "-o", "ServerAliveCountMax=2",
            "-o", "ClearAllForwardings=yes", "-o", "ForwardAgent=no", "-o", "ForwardX11=no", "-o", "PermitLocalCommand=no", "-o", "RemoteCommand=none",
            "-o", "ControlMaster=no",
            "--", "dev@dev-vm", "exec sh -c 'exec \"$HOME/.notch-hub/notch-remote\" bridge 1'",
        ])
    }

    /// `ssh -G` reads what it is given, tells what it would do, and connects to nobody. No settings of a user are read.
    @Test func sshUnderstandsIt() async throws {
        let process = Process(), output = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/ssh")
        process.arguments = ["-G", "-F", "/dev/null"] + SSHCommand(RemoteHost("dev@dev-vm")!, .bridge).arguments
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let said = String(decoding: try output.fileHandleForReading.readToEnd() ?? Data(), as: UTF8.self).split(separator: "\n").map(String.init)
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
        for line in ["host dev-vm", "user dev", "batchmode yes", "connecttimeout 15", "serveraliveinterval 15", "serveralivecountmax 2", "clearallforwardings yes",
                     "forwardagent no", "forwardx11 no", "permitlocalcommand no", "requesttty false", "controlmaster false"] {
            #expect(said.contains(line), "\(line)")
        }
    }
}

@Suite(.timeLimit(.minutes(1)))
struct ProgramLineTests {
    private let folder: ScratchFolder
    init() throws { folder = try ScratchFolder() }

    private func line(_ text: String, environment: [String: String] = [:]) throws -> any RemoteLine {
        try #require(SSHLines(SSHProgram(program: program(text, in: folder), environment: environment)).open(to: RemoteHost("dev-vm")!))
    }

    private func readAll(_ line: any RemoteLine) async -> String {
        var all = Data()
        while let piece = await line.read() { all += piece }
        return String(decoding: all, as: UTF8.self)
    }

    private func isRunning(_ process: Int32) -> Bool { kill(process, 0) == 0 }

    @Test func passesOnBothWaysAsItComes() async throws {
        let line = try line("exec cat")
        for word in ["one", "two\0\u{FF}", String(repeating: "a", count: 10_000)] {
            #expect(line.send(Data(word.utf8)) == .complete)
            var got = Data()
            while got.count < word.utf8.count, let piece = await line.read() { got += piece }
            #expect(got == Data(word.utf8))
        }
        line.end()
        #expect(await line.read() == nil)
        #expect(await line.ending() == .ended(code: 0), "it was given the time to end by itself")
        #expect(line.send(Data("x".utf8)) == .nothing)
    }

    @Test func tellsTheProgramOnlyWhatItNeeds() async throws {
        let given = ["HOME": "/h", "USER": "dev", "PATH": "/usr/bin:/bin", "SSH_AUTH_SOCK": "/s", "TMPDIR": "/t", "ANTHROPIC_API_KEY": "x", "LANG": "y", "SSH_ASKPASS": "z"]
        let said = await readAll(try line("/usr/bin/env; echo \"$@\"", environment: given)).split(separator: "\n").map(String.init)
        let names = Set(said.dropLast().compactMap { $0.split(separator: "=").first.map(String.init) }).subtracting(["PWD", "SHLVL", "_", "OLDPWD"]) // the shell's own
        #expect(names == ["HOME", "USER", "PATH", "SSH_AUTH_SOCK", "TMPDIR"])
        #expect(said.last?.hasSuffix("-- dev-vm " + RemoteCommand.bridge.text) == true)
    }

    @Test(arguments: [("exit 0", LineEnding.ended(code: 0)), ("exit 3", .ended(code: 3)), ("exit 127", .ended(code: 127)), ("exit 255", .unreached), ("kill -9 $$", .unreached)])
    func tellsHowItEnded(text: String, ending: LineEnding) async throws {
        let line = try line("echo last; echo secret >&2; \(text)")
        #expect(await readAll(line) == "last\n")
        #expect(await line.ending() == ending)
        #expect(await line.ending() == ending) // to whoever asks later too
        line.end()
        line.end()
    }

    /// Somebody else may have been given the other end. When the program is over, so is the line.
    @Test func aChildThatStaysDoesNotKeepItOpen() async throws {
        let line = try line("sleep 40 & echo said; exit 0"), start = ContinuousClock.now
        #expect(await readAll(line) == "said\n")
        #expect(start.duration(to: .now) < .seconds(20))
    }

    /// One that is not read does not fill our memory, and one that does not listen does not hold us up.
    @Test func neverWaitsForOneThatDoesNotListen() async throws {
        let line = try line("exec sleep 60")
        let piece = Data(count: 50_000)
        var outcomes: [WriteOutcome] = []
        while outcomes.last ?? .complete == .complete, outcomes.count < 100 { outcomes.append(line.send(piece)) }
        #expect(outcomes.last != .complete)
        #expect(line.send(piece) == .nothing, "there is no room at all now")
        line.end()
        #expect(await line.ending() == .unreached)
    }

    @Test func whoeverReadsIsToldOfTheEndAtOnce() async throws {
        let line = try line("trap '' TERM; echo $$; exec sleep 3")
        let first = await line.read()
        let process = try #require(first.flatMap { Int32(String(decoding: $0, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)) })
        async let next = line.read()
        try await Task.sleep(for: .milliseconds(50))
        line.end()
        #expect(await next == nil)
        #expect(isRunning(process), "nobody waited for it")
    }

    @Test func aProgramThatIsNotThereIsNoLine() {
        #expect(SSHLines(SSHProgram(program: folder.file("nothing"), environment: [:])).open(to: RemoteHost("dev-vm")!) == nil)
    }

    @Test func oneThatHasEndedTakesNothing() async throws {
        let line = try line("exit 0")
        _ = await line.ending()
        #expect(line.send(Data("x".utf8)) == .nothing) // and no signal ends us
    }
}
