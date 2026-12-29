import Foundation
import Programs
import Quarantine
import Synchronization
import SystemWatch
import Testing
import TestSupport
@testable import EnvaiAdapter
@testable import Transport

/// One thing as envai writes it.
private func item(_ id: String = "20261228-100000-demo", digest: String = "d1", place: String = "/h/.claude/skills/demo", files: String = #"["SKILL.md"]"#) -> String {
    #"{"id":"\#(id)","digest":"\#(digest)","original":"\#(place)","isTaken":false,"movedAt":"2026-12-28T10:00:00Z","profile":null,"envai":"1.0.0","timesBefore":2,"files":\#(files),"links":["to\u202Ekey"],"findings":[{"file":"\#(place)/SKILL.md","inside":"SKILL.md","line":3,"rule":"fetch-run","says":"downloads code and runs it","means":"Whoever owns it\u202E decides.","text":"curl x\u202E | sh"},{"file":"/h/out.sh","inside":null,"line":null,"rule":"r","says":"s","text":"t"}]}"#
}

private func listing(_ items: [String] = [item()], version: Int = 1, asker: String = "null") -> String {
    #"{"version":\#(version),"isOn":true,"lastRun":"x","asker":\#(asker),"quarantine":[\#(items.joined(separator: ","))],"left":[{"path":"/h/CLAUDE.md","why":"part of the setup"}]}"#
}

private func thing(_ json: String = item()) throws -> QuarantinedThing {
    QuarantinedThing(try JSONDecoder().decode(EnvaiListing.Item.self, from: Data(json.utf8)), home: "/h")
}

struct EnvaiListingTests {
    @Test func everythingIsTakenAndSafeToShow() throws {
        let thing = try thing()
        #expect(thing.name == "demo" && thing.place == "~/.claude/skills/demo" && thing.timesBefore == 2 && !thing.isTaken)
        #expect(thing.moved == Date(timeIntervalSince1970: 1_798_452_000))
        #expect(thing.links == ["to⟨U+202E⟩key"])
        #expect(thing.findings == [
            .init(file: "SKILL.md", line: 3, says: "downloads code and runs it", means: "Whoever owns it⟨U+202E⟩ decides.", text: "curl x⟨U+202E⟩ | sh"), .init(file: "~/out.sh", line: nil, says: "s", text: "t"),
        ])
    }

    @Test(arguments: ["", "{}", "[]", "The watch is on", listing(version: 2)])
    func anotherFormatIsNone(text: String) { #expect(EnvaiListing(Data(text.utf8)) == nil) }
}

/// Runs the work of a task, and tells a test at the moment some is brought, on the very thread that brings it.
private final class WatchedExecutor: TaskExecutor {
    private let queue = DispatchQueue(label: "WatchedExecutor")
    private let onWork = Mutex<(@Sendable () -> Void)?>(nil)
    func watch(_ look: (@Sendable () -> Void)?) { onWork.withLock { $0 = look } }
    func enqueue(_ job: consuming ExecutorJob) {
        let job = UnownedJob(job), look = onWork.withLock { $0 }
        look?()
        queue.async { job.runSynchronously(on: self.asUnownedTaskExecutor()) }
    }
}

@Suite(.timeLimit(.minutes(1)))
struct StartDeskTests {
    private struct Line: Connection {
        let id = UUID()
        func reply(_ payload: Data) async -> WriteOutcome { .nothing }
        func close() {}
    }

    /// While a task is cancelled the runtime holds it, and `leave` wants the desk. So nobody may hold the desk and want the task, as whoever wakes it does.
    @Test func whoeverListensIsWokenWithoutHoldingTheDesk() async throws {
        let desk = StartDesk(), executor = WatchedExecutor(), looks = Mutex([Bool]()), heard = Counter(), line = Line()
        let starts = desk.starts()
        let listening = Task(executorPreference: executor) { for await _ in starts { heard.add() } }
        try await Task.sleep(for: .milliseconds(50)) // it waits
        executor.watch {
            let isFree = DispatchSemaphore(value: 0)
            Thread.detachNewThread { desk.closed(UUID()); isFree.signal() }
            let answer = isFree.wait(timeout: .now() + 1) == .success
            looks.withLock { $0.append(answer) }
        }
        #expect(desk.takes(StoppedStart(id: line.id, agent: "Claude", folder: "~", files: []), on: line))
        #expect(await eventually { heard.count == 1 })
        try await Task.sleep(for: .milliseconds(50))
        desk.closed(line.id)
        #expect(await eventually { heard.count == 2 })
        executor.watch(nil)
        listening.cancel()
        await listening.value
        let all = looks.withLock { $0 }
        #expect(all.count >= 2 && all.allSatisfy(\.self), "\(all)")
        #expect(!desk.takes(StoppedStart(id: line.id, agent: "Claude", folder: "~", files: []), on: line), "nobody listens any more")
    }
}

@Suite(.timeLimit(.minutes(1)))
struct AskingDoorTests {
    private let scratch: ScratchFolder
    private let folder: SocketFolder
    init() throws { scratch = try ScratchFolder(); folder = SocketFolder(scratch.url) }

    /// Opens a door for as long as `work` runs.
    private func with(canShow: Bool = true, notices: Counter = Counter(), _ work: (AskingDoor) async throws -> Void) async rethrows {
        let door = AskingDoor(in: folder, home: "/h") { canShow }
        let answering = Task { await door.answer { notices.add() } }
        #expect(await eventually { door.isOpen })
        try await work(door)
        answering.cancel()
        await answering.value
        #expect(!door.isOpen)
    }

    private func ask(_ text: String, for patience: Duration = .seconds(5)) async -> String? {
        guard let own = try? ownRequirement(), let requirement = CodeRequirement(own) else { Issue.record("no signature"); return nil }
        let folder = folder
        return await withCheckedContinuation { continuation in
            Thread.detachNewThread {
                let limits = SocketClient.Limits(acknowledgement: .seconds(2), reply: patience)
                let answer = try? SocketClient(in: folder, trusting: requirement, limits: limits).ask(Data(text.utf8))
                continuation.resume(returning: answer.map { String(decoding: $0, as: UTF8.self) })
            }
        }
    }

    private func restore(_ item: String = item()) -> String { #"{"version":1,"kind":"restore","item":\#(item)}"# }
    private let allow = #"{"version":1,"answer":"allow"}"#, deny = #"{"version":1,"answer":"deny"}"#

    @Test func onlyWhatWasClickedIsAllowedAndOnlyOnce() async throws {
        try await with { door in
            #expect(await ask(restore()) == deny, "nobody clicked")
            let thing = try thing()
            await door.wanting(thing) {
                #expect(await ask(restore(item("another"))) == deny)
                #expect(await ask(restore(item(digest: "d2"))) == deny)
                #expect(await ask(restore(item(files: #"["SKILL.md","more"]"#))) == deny)
                #expect(await ask(restore()) == allow, "a wrong question does not use up the click")
                #expect(await ask(restore()) == deny, "one click, one yes")
            }
            await door.wanting(thing) {}
            #expect(await ask(restore()) == deny, "the click is over")
        }
    }

    private let start = #"{"version":1,"kind":"start","start":{"agent":"Claude","folder":"/h/shop","files":[{"path":"/h/shop/CLAUDE.md","digest":"d","findings":[{"file":"/h/shop/CLAUDE.md","line":3,"rule":"fetch-run","says":"downloads code","means":"m","text":"curl\u202E"}]}]}}"#

    /// What the desk has said so far.
    private final class Heard: Sendable {
        private let all = Mutex<[StartEvent]>([])
        var events: [StartEvent] { all.withLock { $0 } }
        var asked: [StoppedStart] { events.compactMap { if case .asks(let start) = $0 { start } else { nil } } }
        func listen(to desk: StartDesk) -> Task<Void, Never> {
            let starts = desk.starts()
            return Task { for await event in starts { all.withLock { $0.append(event) } } }
        }
    }

    @Test(arguments: [true, false]) func aStartWaitsForItsAnswerAndHoldsUpNothingElse(isTrusted: Bool) async throws {
        try await with { door in
            let heard = Heard(), listening = heard.listen(to: door.desk)
            defer { listening.cancel() }
            async let answer = ask(start)
            #expect(await eventually { heard.asked.count == 1 })
            let asked = try #require(heard.asked.first)
            #expect(asked.agent == "Claude" && asked.folder == "~/shop")
            #expect(asked.files == [.init(place: "~/shop/CLAUDE.md", findings: [.init(file: "CLAUDE.md", line: 3, says: "downloads code", means: "m", text: "curl⟨U+202E⟩")])])
            #expect(await ask(start) == nil, "one at a time")
            #expect(await ask(restore()) == deny, "the door goes on answering")
            await door.desk.answer(UUID(), with: AskingDoor.answer(true))
            await door.desk.answer(asked.id, with: AskingDoor.answer(isTrusted))
            #expect(await answer == (isTrusted ? allow : deny))
            #expect(heard.asked.count == 1)
            async let next = ask(start)
            #expect(await eventually { heard.asked.count == 2 }, "then the next can be asked about")
            await door.desk.answer(try #require(heard.asked.last).id, with: AskingDoor.answer(false))
            #expect(await next == deny)
        }
    }

    @Test func aStartIsNotAskedAboutWhereNobodyCanSeeIt() async throws {
        await with(canShow: false) { door in
            let heard = Heard(), listening = heard.listen(to: door.desk)
            defer { listening.cancel() }
            #expect(await ask(start) == nil && heard.events.isEmpty)
        }
    }

    @Test func theCardGoesWhenEnvaiHangsUp() async throws {
        try await with { door in
            let heard = Heard(), listening = heard.listen(to: door.desk)
            defer { listening.cancel() }
            #expect(await ask(start, for: .milliseconds(300)) == nil)
            let id = try #require(heard.asked.first).id
            #expect(await eventually { heard.events.last == .over(id) })
        }
    }

    @Test func aStartIsAskedAboutOnlyWhileSomebodyListens() async throws {
        await with { door in
            #expect(await ask(start) == nil, "nobody listens")
            let heard = Heard(), listening = heard.listen(to: door.desk)
            async let answer = ask(start)
            #expect(await eventually { heard.asked.count == 1 })
            listening.cancel()
            let since = ContinuousClock.now
            #expect(await answer == nil, "the one who asked the user has gone")
            #expect(.now - since < .seconds(2), "envai is told at once")
        }
    }

    @Test func twoClicksDoNotDisturbEachOther() async throws {
        try await with { door in
            let first = try thing(), second = try thing(item("another"))
            await door.wanting(first) {
                await door.wanting(second) { #expect(await ask(restore(item("another"))) == allow) }
                #expect(await ask(restore()) == allow, "the end of the second leaves the first")
            }
        }
    }

    @Test(arguments: ["", "junk", #"{"version":2,"kind":"restore","item":\#(item())}"#, #"{"version":2,"kind":"restore"}"#, #"{"version":1,"kind":"restore"}"#, #"{"version":1,"kind":"trust"}"#])
    func whatIsNotUnderstoodGetsNoAnswer(text: String) async throws {
        try await with { door in
            let thing = try thing()
            await door.wanting(thing) { #expect(await ask(text) == nil) }
        }
    }

    @Test(arguments: [true, false])
    func aNoticeIsTakenOnlyWhereItCanBeSeen(canShow: Bool) async {
        let notices = Counter()
        await with(canShow: canShow, notices: notices) { _ in
            #expect(await ask(#"{"version":1,"kind":"notice","text":"x"}"#) == (canShow ? #"{"version":1,"shown":true}"# : nil))
        }
        #expect(notices.count == (canShow ? 1 : 0))
    }

    @Test func aDoorThatCannotBeOpenedIsLeftShut() async throws {
        let other = try SocketServer(in: folder)
        defer { other.stop() }
        let door = AskingDoor(in: folder, home: "/h") { true }
        await door.answer {}
        #expect(!door.isOpen)
    }
}

final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var number = 0
    func add() { lock.withLock { number += 1 } }
    var count: Int { lock.withLock { number } }
}

/// A script in place of envai.
@Suite(.timeLimit(.minutes(1)))
struct EnvaiKeeperTests {
    private let home: ScratchHome
    private let scratch: ScratchFolder
    init() throws { home = try ScratchHome(); scratch = try ScratchFolder() }

    private func envai(_ script: String) throws {
        let file = try home.write(".local/bin/envai", "#!/bin/sh\n\(script)\n")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
    }

    private func keeper(helper: URL? = nil) -> EnvaiKeeper {
        EnvaiKeeper(
            programs: LocalPrograms(home: home.url, environment: ["PATH": "/usr/bin"], places: []), helper: helper, meetingIn: SocketFolder(scratch.url), canShow: { true }
        )
    }

    /// Prints what stands in the file `listing`, and writes down what it was asked.
    private func lists(_ text: String) throws {
        try home.write("listing", text)
        try envai(#"echo "$@" >> "$HOME/asked"; [ "$2" = --json ] && cat "$HOME/listing"; [ "$3" != refused ]"#)
    }

    @Test func withoutEnvaiOrWithAnOldOneThereIsNoShelf() async throws {
        #expect(await keeper().look() == nil && !keeper().isHere)
        try envai("echo 'error: unexpected argument' >&2; exit 2")
        #expect(await keeper().look() == nil)
        try envai("echo 'The watch is on'")
        #expect(await keeper().look() == nil && keeper().isHere)
    }

    @Test func tellsWhatIsThereAndHowItIsPutBack() async throws {
        try lists(listing())
        let helper = try home.write("it's/notch-envai"), keeper = keeper(helper: helper)
        let shelf = try #require(await keeper.look())
        #expect(shelf.things.map(\.name) == ["demo"] && shelf.left == [LeftThing(place: "/h/CLAUDE.md", why: "part of the setup")])
        #expect(shelf.puttingBack == .impossible, "nobody is at the door")

        let listening = Task { for await _ in keeper.events() {} }
        defer { listening.cancel() }
        let command = "envai asker on '\(helper.path.replacing("'", with: #"'\''"#))'"
        #expect(await eventually { await keeper.look()?.puttingBack == .needs(command: command) })
        for (from, isAsLet, expected) in [(helper.path, "true", PuttingBack.possible), (helper.path, "false", .needs(command: command)), ("/other", "true", .needs(command: command))] {
            try lists(listing(asker: #"{"from":"\#(from)","isAsLet":\#(isAsLet)}"#))
            #expect(await keeper.look()?.puttingBack == expected)
        }
        #expect(await self.keeper().look()?.puttingBack == .impossible, "there is no helper")
    }

    @Test func putsBackByEnvaiAlone() async throws {
        try lists(listing())
        #expect(await keeper().putBack(try thing()))
        #expect(try String(contentsOf: home.url.appending(path: "asked"), encoding: .utf8) == "watch restore 20261228-100000-demo\n")
        #expect(await !keeper().putBack(try thing(item("refused"))))
    }

    @Test func aChangeInTheQuarantineIsToldOfAlsoWhenItIsMadeLater() async throws {
        let seen = Counter(), keeper = keeper()
        let listening = Task { for await event in keeper.events() where event == .changed { seen.add() } }
        try await Task.sleep(for: .milliseconds(300))
        let before = seen.count
        try home.write(".config/envai/scan/quarantine/x/manifest.json", "{}")
        #expect(await eventually { seen.count > before })
        listening.cancel()
        await listening.value
    }
}

/// The built helper as envai runs it: no surroundings, a question on its input.
@Suite(.timeLimit(.minutes(1)))
struct EnvaiHelperTests {
    /// What it prints. It always ends well: envai reads an answer or none.
    private func says(_ arguments: [String], _ question: Data) async throws -> String {
        let result = try await run(arguments, question)
        #expect(result.status == 0)
        return result.printed
    }

    private func run(_ arguments: [String], _ question: Data) async throws -> (printed: String, status: Int32) {
        let process = Process(), input = Pipe(), output = Pipe()
        process.executableURL = Bundle(for: ScratchFolder.self).bundleURL.deletingLastPathComponent().appending(path: "notch-envai")
        (process.arguments, process.environment, process.standardInput, process.standardOutput) = (arguments, [:], input, output)
        process.currentDirectoryURL = URL(filePath: "/")
        try process.run()
        return await withCheckedContinuation { continuation in
            Thread.detachNewThread {
                _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
                try? input.fileHandleForWriting.write(contentsOf: question)
                try? input.fileHandleForWriting.close()
                let printed = (try? output.fileHandleForReading.readToEnd()) ?? Data()
                process.waitForEnd()
                continuation.resume(returning: (String(decoding: printed, as: UTF8.self), process.terminationStatus))
            }
        }
    }

    /// As Ctrl+C at a start: envai is gone, and the program it had started has nobody to tell.
    @Test func hangsUpWhenEnvaiIsGone() async throws {
        let scratch = try ScratchFolder(), server = try SocketServer(in: SocketFolder(scratch.url)), received = Counter(), closed = Counter()
        let listening = Task {
            for await event in server.events { if case .received = event { received.add() } else { closed.add() } }
        }
        let helper = Bundle(for: ScratchFolder.self).bundleURL.deletingLastPathComponent().appending(path: "notch-envai").path, own = try ownRequirement()
        try Data("{}".utf8).write(to: scratch.url.appending(path: "question"))
        let shell = Process()
        shell.executableURL = URL(filePath: "/bin/sh")
        shell.arguments = ["-c", #""$1" "$2" "$3" < "$2/question"; true"#, "sh", helper, scratch.url.path, own]
        shell.standardOutput = FileHandle.nullDevice
        try shell.run()
        #expect(await eventually { received.count == 1 })
        try await Task.sleep(for: .milliseconds(600)) // longer than it waits for a first word
        #expect(closed.count == 0)
        kill(shell.processIdentifier, SIGKILL)
        #expect(await eventually { closed.count == 1 })
        server.stop()
        await listening.value
    }

    @Test func bringsTheAnswerOfTheAppItKnowsAndNothingElse() async throws {
        let scratch = try ScratchFolder(), server = try SocketServer(in: SocketFolder(scratch.url))
        let asked = Task {
            var all: [Data] = []
            for await event in server.events {
                guard case .received(let connection, let payload) = event else { continue }
                all.append(payload)
                _ = await connection.reply(Data("yes".utf8))
            }
            return all
        }
        let question = Data(#"{"a":"\#(String(repeating: "x", count: 300_000))"}"#.utf8), place = scratch.url.path, own = try ownRequirement()
        #expect(try await says([place, own], question) == "yes")
        #expect(try await says([place, foreignRequirement], question) == "")
        #expect(try await says([place, "nonsense"], question) == "")
        #expect(try await says([place], question) == "", "a build that names no app asks nobody")
        #expect(try await says([place, own], Data()) == "")
        #expect(try await says([place, own], Data(repeating: 32, count: 1_000_001)) == "")
        server.stop()
        #expect(await asked.value == [question])
        #expect(try await says([place, own], question) == "", "no app")
    }
}
