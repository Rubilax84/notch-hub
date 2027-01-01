import Core
import Foundation
import Synchronization
import Testing
import TestSupport
@testable import SystemWatch

private extension Pipe {
    /// Has a shell go on that reads a line from it. That it is closed would not do: what another test starts at the same time may hold it open.
    func end() {
        try? fileHandleForWriting.write(contentsOf: Data("\n".utf8))
        try? fileHandleForWriting.close()
    }
}

struct GrowingPauseTests {
    @Test func growsUpToALimitAndBeginsAnewWhenAllIsWell() {
        var pause = GrowingPause()
        #expect(pause.after(isFailing: false) == nil)
        #expect((0..<7).map { _ in pause.after(isFailing: true) } == [0.25, 0.5, 1, 2, 4, 8, 8])
        #expect(pause.after(isFailing: false) == nil && pause.after(isFailing: true) == 0.25)
    }
}

struct SystemProgramsTests {
    /// `/usr/bin/tail` holds the file it follows open.
    @Test func findsAProgramByItsNameWithTheFilesItHolds() async throws {
        let home = try ScratchHome(), file = try home.write("held \u{1F512}.log", "x")
        let tail = Process()
        tail.executableURL = URL(filePath: "/usr/bin/tail")
        tail.arguments = ["-f", file.path(percentEncoded: false)]
        tail.standardOutput = FileHandle.nullDevice
        try tail.run()
        defer { tail.terminate() }
        let id = tail.processIdentifier, stranger = SystemPrograms(hub: 1_000_000)
        #expect(await eventually { stranger.openFiles(of: id).contains { $0.path.hasSuffix(file.lastPathComponent) } })

        let found = try #require(stranger.running("tail").first { $0.id == id })
        #expect(!found.isOnItsOwn && abs(found.started.timeIntervalSinceNow) < 30)
        #expect(!stranger.running("tai").contains { $0.id == id })
        #expect(!SystemPrograms().running("tail").contains { $0.id == id }, "what the hub has started is nobody's session")

        tail.terminate()
        tail.waitForEnd()
        #expect(!stranger.running("tail").contains { $0.id == id } && stranger.openFiles(of: id).isEmpty)
    }

    /// Each has a parent, and `launchd` is not of this user.
    @Test func tellsAServiceFromAProgramInATerminal() throws {
        let agents = SystemPrograms().running("cfprefsd")
        #expect(!agents.isEmpty && agents.allSatisfy { $0.isOnItsOwn && !$0.hasTerminal })
    }
}

struct OwnFilesTests {
    @Test func onlyAnOrdinaryFileOfTheUserCounts() throws {
        let home = try ScratchHome(), file = try home.write("a")
        let link = home.url.appending(path: "link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file)
        #expect(file.isOwnFile && !link.isOwnFile && !home.url.isOwnFile)
        #expect(!URL(filePath: "/etc/hosts").isOwnFile && !home.url.appending(path: "none").isOwnFile)
        #expect(link.withoutLinks.lastPathComponent == "a" && home.url.appending(path: "none").withoutLinks.lastPathComponent == "none")
    }
}

struct WatchedSourceTests {
    /// Tells each time how often it was asked.
    private final class Bench: Sendable {
        struct State { var looks = 0, told = 0, isIncomplete = false, processes: Set<Int32> = [], parents: Set<Int32> = [], isStill = false, files: Set<URL> = [] }
        let state = Mutex(State())
        var looks: Int { state.withLock { $0.looks } }
    }

    private struct Looker: SessionLooking {
        let bench: Bench
        func look() -> Look {
            bench.state.withLock { state in
                state.looks += 1
                let name = state.isStill ? "still" : "\(state.looks)"
                let session = Session(id: SessionID(source: .test, value: name), name: name, folder: URL(filePath: "/"), activity: .idle, since: .distantPast, processID: 1)
                return Look(.sessions([session]), processes: state.processes, parents: state.parents, files: state.files, isIncomplete: state.isIncomplete)
            }
        }
    }

    private let bench = Bench()

    private func following(_ folder: URL, gap: Double = 0.05, news: AsyncStream<Void> = AsyncStream { $0.finish() }) -> Task<Void, Never> {
        let source = WatchedSource(.test, folders: [folder], gap: gap, news: { news }) { [bench] in Looker(bench: bench) }
        return Task { [bench] in for await _ in source.reports() { bench.state.withLock { $0.told += 1 } } }
    }

    @Test func looksAgainOnlyWhenSomethingChangesAlsoInAFolderMadeLater() async throws {
        let home = try ScratchHome(), task = following(home.url.appending(path: "later/sessions", directoryHint: .isDirectory))
        defer { task.cancel() }
        #expect(await eventually { bench.looks == 1 })
        try await Task.sleep(for: .milliseconds(500))
        #expect(bench.looks == 1)
        try home.write("later/sessions/a", "1")
        #expect(await eventually { bench.looks >= 2 })
    }

    @Test func manyChangesAreFewLooksAndTheLastIsSeen() async throws {
        let home = try ScratchHome(), file = try home.write("a"), task = following(home.url, gap: 0.6)
        defer { task.cancel() }
        #expect(await eventually { bench.looks >= 1 })
        for _ in 0..<12 {
            try home.append("x", to: file)
            try await Task.sleep(for: .milliseconds(100))
        }
        let during = bench.looks
        #expect(during <= 5)
        #expect(await eventually { bench.looks > during } || during >= 3, "the look that is due comes by itself")
    }

    @Test func theEndOfAProcessIsAChange() async throws {
        let home = try ScratchHome(), sleeper = Process()
        sleeper.executableURL = URL(filePath: "/bin/sleep")
        sleeper.arguments = ["60"]
        try sleeper.run()
        bench.state.withLock { $0.processes = [sleeper.processIdentifier] }
        let task = following(home.url)
        defer { task.cancel() }
        #expect(await eventually { bench.looks == 1 })
        sleeper.terminate()
        #expect(await eventually { bench.looks >= 2 })
    }

    /// It starts one with the first line of `input`, and ends it with the second. It has said that it is there.
    private func shellThatStartsAnother(_ input: Pipe) async throws -> Process {
        let shell = Process(), output = Pipe()
        shell.executableURL = URL(filePath: "/bin/sh")
        shell.arguments = ["-c", "echo; read line; /bin/sleep 60 > /dev/null & read line; kill $!"]
        (shell.standardInput, shell.standardOutput) = (input, output)
        try shell.run()
        for try await _ in output.fileHandleForReading.bytes { break }
        return shell
    }

    @Test func aProcessThatStartsAnotherIsAChange() async throws {
        let home = try ScratchHome(), input = Pipe(), shell = try await shellThatStartsAnother(input)
        defer { input.end() }
        bench.state.withLock { $0.parents = [shell.processIdentifier] }
        let task = following(home.url.appending(path: "none", directoryHint: .isDirectory)) // macOS may tell of a new folder only now
        defer { task.cancel() }
        #expect(await eventually { bench.looks == 1 })
        try await Task.sleep(for: .milliseconds(300))
        #expect(bench.looks == 1)
        try input.fileHandleForWriting.write(contentsOf: Data("\n".utf8))
        #expect(await eventually { bench.looks >= 2 })
    }

    /// The look that was due comes before the child is what it is for, and another one after it.
    @Test func aProcessThatStartsWhileALookIsDueIsLookedForOnceMore() async throws {
        let home = try ScratchHome(), input = Pipe(), (news, teller) = AsyncStream.makeStream(of: Void.self), shell = try await shellThatStartsAnother(input)
        defer { input.end() }
        bench.state.withLock { $0.parents = [shell.processIdentifier] }
        let task = following(home.url, gap: 0.15, news: news) // shorter than a child is given
        defer { task.cancel() }
        #expect(await eventually { bench.looks == 1 })
        teller.yield()
        #expect(await eventually { bench.looks == 2 })
        teller.yield()
        try input.fileHandleForWriting.write(contentsOf: Data("\n".utf8))
        #expect(await eventually { bench.looks >= 4 })
    }

    @Test func whatSomebodySaysIsAChange() async throws {
        let home = try ScratchHome(), (news, teller) = AsyncStream.makeStream(of: Void.self), task = following(home.url, news: news)
        defer { task.cancel() }
        #expect(await eventually { bench.looks == 1 })
        teller.yield()
        #expect(await eventually { bench.looks == 2 })
    }

    @Test func aWriteIntoAnOpenFileIsAChangeAlsoAfterAnotherTookItsPlace() async throws {
        let home = try ScratchHome(), elsewhere = try ScratchHome(), file = try home.write("log")
        bench.state.withLock { $0.files = [file, home.url.appending(path: "none")] }
        let task = following(elsewhere.url)
        defer { task.cancel() }
        #expect(await eventually { bench.looks == 1 })
        for _ in 0..<2 {
            let writer = try FileHandle(forWritingTo: file)
            for _ in 0..<2 {
                try await Task.sleep(for: .milliseconds(200))
                let before = bench.looks
                try writer.write(contentsOf: Data("x".utf8))
                #expect(await eventually { bench.looks > before })
            }
            try await Task.sleep(for: .milliseconds(200))
            let before = bench.looks
            try home.write("new")
            _ = try FileManager.default.replaceItemAt(file, withItemAt: home.url.appending(path: "new"))
            #expect(await eventually { bench.looks > before })
            try await Task.sleep(for: .milliseconds(200)) // the next look has found the new one
        }
        bench.state.withLock { $0.files = [] }
        try home.append("x", to: file)
        try await Task.sleep(for: .milliseconds(300))
        let last = bench.looks
        try home.append("x", to: file)
        try await Task.sleep(for: .milliseconds(300))
        #expect(bench.looks == last, "no longer watched")
    }

    @Test func whatCouldNotBeReadIsTriedAgainByItself() async throws {
        let home = try ScratchHome()
        bench.state.withLock { $0.isIncomplete = true }
        let task = following(home.url)
        defer { task.cancel() }
        #expect(await eventually { bench.looks >= 3 })
        bench.state.withLock { $0.isIncomplete = false }
        try await Task.sleep(for: .milliseconds(1200))
        let settled = bench.looks
        try await Task.sleep(for: .milliseconds(1200))
        #expect(bench.looks == settled)
    }

    @Test func theSameIsNotToldTwiceAndNothingAfterTheEnd() async throws {
        let home = try ScratchHome()
        bench.state.withLock { $0.isStill = true }
        let task = following(home.url)
        #expect(await eventually { bench.looks == 1 })
        try home.write("a")
        #expect(await eventually { bench.looks >= 2 })
        try await Task.sleep(for: .milliseconds(300))
        #expect(bench.state.withLock { $0.told } == 1)
        task.cancel()
        try await Task.sleep(for: .milliseconds(200))
        let last = bench.looks
        try home.write("b")
        try await Task.sleep(for: .milliseconds(500))
        #expect(bench.looks == last)
    }
}

struct ProcessArgumentsTests {
    private func arguments(_ count: Int32, _ text: String) -> [UInt8] { withUnsafeBytes(of: count, Array.init) + Array(text.utf8) }

    @Test(arguments: [
        (2, "/bin/claude\0\0\0claude\0-p\0HOME=/\0", true), (2, "/bin/claude\0claude\0--print\0", true),
        (3, "/bin/claude\0claude\0\0-p\0", true),                 // an empty one before it
        (1, "/bin/claude\0claude\0-p\0", false),                  // the environment begins there
        (1, "/bin/claude\0-p\0", false),                          // its own name
        (2, "/bin/claude\0claude\0say -p now\0", false), (2, "/bin/claude\0claude\0-pc\0", false),
        (9, "/bin/claude\0claude\0-p", false), (-1, "/bin/claude\0claude\0-p\0", false), (2, "", false), (2, "\0\0", false),
    ] as [(Int32, String, Bool)])
    func anArgumentCountsOnlyAsAWhole(count: Int32, text: String, isThere: Bool) {
        arguments(count, text).withUnsafeBytes { #expect(ProcessArguments($0).contains(anyOf: ["-p", "--print"]) == isThere) }
    }

    @Test(arguments: [
        (2, "/bin/a\0\0a\0-p\0HOME=/x\0URL=one\0URL=two\0\0", "one"), (1, "/bin/a\0a\0URL=\0\0", ""), (1, "/bin/a\0a\0URL=a=b\0", "a=b"),
        (2, "/bin/a\0a\0URL=argument\0HOME=/\0\0", nil),                  // said on the command line
        (1, "/bin/a\0a\0MY_URL=one\0URLS=two\0URL\0\0", nil), (1, "/bin/a\0a\0HOME=/\0\0URL=behind the end\0", nil),
        (1, "/bin/a\0a\0URL=cut off", nil), (1, "/bin/a\0a\0\0", nil), (9, "/bin/a\0a\0URL=one\0", nil), (1, "", nil),
    ] as [(Int32, String, String?)])
    func aVariableIsFoundByItsWholeName(count: Int32, text: String, value: String?) {
        arguments(count, text).withUnsafeBytes { #expect(ProcessArguments($0).variable("URL") == value) }
    }

    /// Of a program that is not of macOS itself: of those it tells no variables.
    @Test func theSystemTellsAVariableOfAProcess() throws {
        let own = ProcessInfo.processInfo, system = SystemProcessInspector()
        #expect(try system.variable("PATH", of: own.processIdentifier) == #require(own.environment["PATH"]))
        #expect(system.variable("NOTCH_NOT_THERE", of: own.processIdentifier) == nil && system.variable("PATH", of: 0) == nil && system.variable("PATH", of: Int32.max) == nil)
    }

    @Test func fewerBytesThanANumberAreNoArguments() {
        [UInt8](arrayLiteral: 1, 0).withUnsafeBytes { #expect(!ProcessArguments($0).contains(anyOf: ["-p"])) }
    }

    @Test func theSystemTellsTheArgumentsOfAProcess() throws {
        let process = Process(), input = Pipe()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = ["-c", "read line", "name", "-p"]
        process.standardInput = input
        try process.run()
        defer { input.end(); process.waitForEnd() }
        let system = SystemProcessInspector(), id = process.processIdentifier
        #expect(system.wasStarted(id, withAnyOf: ["-p"]) && !system.wasStarted(id, withAnyOf: ["--print"]))
        #expect(!system.wasStarted(0, withAnyOf: ["-p"]) && !system.wasStarted(Int32.max, withAnyOf: ["-p"]))
        #expect(system.children(of: ProcessInfo.processInfo.processIdentifier).contains(id))
        #expect(system.children(of: 0).isEmpty && system.children(of: Int32.max).isEmpty)
        #expect(!system.wasStarted(id, withArgumentContaining: "nowhere to be found") && !system.wasStarted(0, withArgumentContaining: ""))
    }

    /// What the system says while a process becomes another program is no answer.
    @Test(arguments: [
        ([0], true, 1, true), ([EIO, EINVAL, EIO, 0], true, 4, true), ([EINVAL, 0], false, 1, false), ([EPERM, 0], true, 1, false), ([], true, 40, false),
    ] as [([Int32], Bool, Int, Bool)])
    func theArgumentsAreAskedForAgainWhileAProcessTurns(answers: [Int32], mayTell: Bool, asked: Int, isTold: Bool) {
        var asks = 0, pauses = 0
        let told = SystemProcessInspector.insist(mayTell: { mayTell }, pause: { pauses += 1 }) {
            defer { asks += 1 }
            return asks < answers.count ? answers[asks] : EIO // for ever
        }
        #expect(told == isTold && asks == asked && pauses == (asked == 40 ? 40 : asked - 1))
    }

    /// Nobody waits for the arguments of a process that will never tell them.
    @Test func onlyARunningProcessOfThisUserIsOurs() {
        let system = SystemProcessInspector()
        #expect(system.isOurs(getpid()) && !system.isOurs(1) && !system.isOurs(Int32.max) && !system.isOurs(0))
    }

    /// What Codex starts for the agent leads a group of its own, what it starts for itself does not.
    @Test func aCommandIsAChildThatLeadsAGroup() async throws {
        let shell = Process(), system = SystemProcessInspector(), input = Pipe()
        shell.executableURL = URL(filePath: "/bin/sh")
        shell.arguments = ["-c", "/bin/sleep 60 & a=$!; read line; /usr/bin/perl -e 'setpgrp; sleep 60' & b=$!; read line; kill $a $b"]
        shell.standardInput = input
        try shell.run()
        defer { input.end() }
        let id = shell.processIdentifier
        #expect(await eventually { system.children(of: id).count == 1 })
        #expect(system.latestCommand(of: id, besides: []) == nil)
        let before = Date.now
        try input.fileHandleForWriting.write(contentsOf: Data("\n".utf8))
        #expect(await eventually { system.latestCommand(of: id, besides: ["other"]) != nil })
        let began = try #require(system.latestCommand(of: id, besides: []))
        #expect(began >= before - 0.01 && began <= .now)
        #expect(system.latestCommand(of: 99_999_999, besides: []) == nil)
    }

    /// One with a longer name than the system keeps is in `Tests/AppTests/OwnHookTests.swift`.
    @Test func aProgramThatIsNamedIsNoCommand() async throws {
        let shell = Process(), system = SystemProcessInspector(), input = Pipe()
        shell.executableURL = URL(filePath: "/bin/sh")
        shell.arguments = ["-c", "/usr/bin/perl -e 'setpgrp; exec @ARGV' /bin/sleep 60 & read line; kill $!"]
        shell.standardInput = input
        try shell.run()
        defer { input.end() }
        let id = shell.processIdentifier
        #expect(await eventually(tries: 10_000) { system.latestCommand(of: id, besides: ["other", "sleep"]) == nil && system.latestCommand(of: id, besides: []) != nil })
        #expect(system.latestCommand(of: id, besides: ["slee", "sleeper"]) != nil, "only the whole name counts")
    }

    /// `/usr/bin/script` starts a program in a terminal of its own, as a tab does.
    @Test func theSystemTellsTheTerminalOfAProcess() async throws {
        let script = Process()
        script.executableURL = URL(filePath: "/usr/bin/script")
        script.arguments = ["-q", "/dev/null", "/bin/sleep", "60"]
        (script.standardInput, script.standardOutput) = (FileHandle.nullDevice, FileHandle.nullDevice)
        try script.run()
        defer { script.terminate() }
        let system = SystemProcessInspector(), programs = SystemPrograms(hub: 1_000_000)
        func sleeper() -> Int32? { programs.running("sleep").first { system.parent(of: $0.id) == script.processIdentifier }?.id }
        #expect(await eventually { sleeper().flatMap(system.terminal) != nil })
        let id = try #require(sleeper()), terminal = try #require(system.terminal(of: id))
        #expect(terminal.path.hasPrefix("/dev/ttys") && terminal.path.dropFirst(9).allSatisfy(\.isNumber) && access(terminal.path, F_OK) == 0)
        #expect(terminal.started == system.startTime(of: id))
    }

    @Test(arguments: [Int32(-1), 0, 1, 99_999_999]) func withoutATerminalThereIsNone(process: Int32) {
        #expect(SystemProcessInspector().terminal(of: process) == nil)
    }
}
