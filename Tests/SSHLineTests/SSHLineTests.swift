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
            "-o", "ClearAllForwardings=yes", "-o", "ForwardAgent=no", "-o", "GSSAPIDelegateCredentials=no", "-o", "ForwardX11=no", "-o", "PermitLocalCommand=no", "-o", "RemoteCommand=none",
            "-o", "SessionType=default", "-o", "StdinNull=no", "-o", "ForkAfterAuthentication=no", "-o", "UpdateHostKeys=no", "-o", "LogLevel=INFO",
            "-o", "ControlMaster=no",
            "--", "dev@dev-vm", RemoteCommand.bridge.text,
        ])
    }

    /// Whatever shell the user has there: first the line that tells which helper follows, then the helper, which gets all of the input.
    @Test(arguments: ["/bin/sh", "/bin/zsh", "/bin/csh", "/bin/ksh", "/bin/dash"])
    func anyShellStartsTheHelper(shell: String) async throws {
        let folder = try ScratchFolder(), place = folder.file(".notch-hub")
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: false)
        let ssh = try program("for last; do :; done; HOME='\(folder.url.path)' exec \(shell) -c \"$last\"", in: folder)
        func said() async throws -> (String, LineEnding) {
            let line = try #require(SSHLines(SSHProgram(program: ssh, environment: ["PATH": "/usr/bin:/bin"])).open(to: RemoteHost("dev-vm")!))
            _ = line.send(Data("input\n".utf8))
            var all = Data()
            while let piece = await line.read() { all += piece }
            return (String(decoding: all, as: UTF8.self), await line.ending())
        }
        let missing = try await said()
        #expect(missing.0 == "\nnotch-hub:helper=\n" && [.ended(code: 126), .ended(code: 127)].contains(missing.1), "both are read as: it is not there")
        try Data("#!/bin/sh\n[ \"$1\" = version ] && { read line; echo 7$line; exit; }\nread line; echo \"$* $line\"\n".utf8).write(to: place.appending(path: "notch-remote"))
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: place.appending(path: "notch-remote").path)
        #expect(try await said() == ("\nnotch-hub:helper=7\nbridge 4 input\n", .ended(code: 0)))
    }

    @Test func aConnectionOfItsOwnLeavesThatOfTheUserAlone() {
        let host = RemoteHost("dev-vm")!, usual = SSHCommand(host, .bridge).arguments
        #expect(SSHCommand(host, .bridge, isAlone: true).arguments == usual.dropLast(3) + ["-o", "ControlPath=none"] + usual.suffix(3))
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
        process.waitForEnd()
        #expect(process.terminationStatus == 0)
        for line in ["host dev-vm", "user dev", "batchmode yes", "connecttimeout 15", "serveraliveinterval 15", "serveralivecountmax 2", "clearallforwardings yes",
                     "forwardagent no", "forwardx11 no", "permitlocalcommand no", "requesttty false", "controlmaster false", "sessiontype default", "stdinnull no", "forkafterauthentication no", "loglevel INFO", "updatehostkeys false", "gssapidelegatecredentials no"] {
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

    @Test(arguments: [("exit 0", LineEnding.ended(code: 0)), ("exit 3", .ended(code: 3)), ("exit 127", .ended(code: 127)), ("exit 255", .unreached(nil)), ("kill -9 $$", .unreached(nil))])
    func tellsHowItEnded(text: String, ending: LineEnding) async throws {
        let line = try line("echo last; echo secret >&2; \(text)")
        #expect(await readAll(line) == "last\n")
        #expect(await line.ending() == ending)
        #expect(await line.ending() == ending) // to whoever asks later too
        line.end()
        line.end()
    }

    /// A server may complain without end. Only the last words count, and nobody waits for the rest to be read.
    @Test func tellsWhyFromTheLastWords() async throws {
        let line = try line("yes 'Host key verification failed.' | head -c 1000000 >&2; echo; echo 'dev@x: Permission denied (publickey).' >&2; exit 255")
        #expect(await line.ending() == .unreached(.refused))
        let other = try self.line("echo 'dev@x: Permission denied (publickey).' >&2; exit 1")
        #expect(await other.ending() == .ended(code: 1), "it was reached")
    }

    /// Somebody else may have been given the other end. When the program is over, so is the line.
    /// A server can have `ssh` pass on as much as the line carries.
    @Test func whoComplainsWithoutEndIsLeft() async throws {
        let line = try line("exec yes complaint >&2"), began = ContinuousClock.now
        #expect(await readAll(line) == "")
        _ = await line.ending()
        #expect(ContinuousClock.now - began < .seconds(20))
    }

    @Test func manyComplaintsAreNoReason() async throws {
        let line = try line("head -c 3000000 /dev/zero >&2; echo here; exec sleep 40")
        #expect(await line.read() == Data("here\n".utf8))
        line.end()
    }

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
        #expect(await line.ending() == .unreached(nil))
    }

    /// A plan of many pages goes back as it came. A pipe has room for 64 KiB.
    @Test func somethingLongIsTakenWholeByOneThatListens() async throws {
        let line = try line("echo ready; head -c 1000000 | wc -c | tr -d ' '"), long = Data(count: 1_000_000)
        #expect(await line.read() == Data("ready\n".utf8))
        try #require(line.send(long) == .complete)
        #expect(await readAll(line) == "1000000\n")
    }

    /// Nobody would hear of its end otherwise, and the server could not even be turned off.
    @Test func oneThatDoesNotEndWhenToldIsEnded() async throws {
        let line = try line("trap '' TERM; echo $$; while :; do sleep 1; done")
        #expect(await line.read() != nil)
        let start = ContinuousClock.now
        line.end()
        #expect(await line.ending() == .unreached(nil))
        #expect(start.duration(to: .now) < .seconds(20))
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

struct ObstacleTests {
    /// What `ssh` 10 says, word for word but for the names.
    @Test(arguments: [
        ("ssh: Could not resolve hostname x: nodename nor servname provided, or not known", Obstacle.unknownName),
        ("ssh: connect to host x port 22: Connection refused\r\n", .closed), ("ssh: connect to host x port 22: Network is unreachable", .noNetwork),
        ("the shop is closed: Connection refused", nil), ("fetch: Network is unreachable", nil), ("ssh: connect to host x port 22: Operation timed out", .noAnswer),
        ("Connection timed out during banner exchange", .noAnswer),
        ("No ED25519 host key is known for x and you have requested strict checking.\nHost key verification failed.", .unknownKey),
        ("Offending ED25519 key in /k:1\nHost key for x has changed and you have requested strict checking.\r\nHost key verification failed.\r\n", .changedKey),
        ("dev@x: Permission denied (publickey,password).", .refused), ("Received disconnect from x port 22:2: Too many authentication failures", .refused),
        ("Permission denied (a banner)\nssh: connect to host x port 22: No route to host", .noWay), ("ssh: connect to host x port 22: No route to host\r\n", .noWay),
        ("bash: /root/x: Permission denied", nil), ("", nil), ("something new", nil),
    ] as [(String, Obstacle?)])
    func isReadFromWhatSSHSays(complaint: String, obstacle: Obstacle?) {
        #expect(Obstacle(complaint: complaint) == obstacle)
    }
}
