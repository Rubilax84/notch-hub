@testable import ClaudeAdapter
import Core
import Dispatch
import Foundation
import Synchronization
import SystemWatch
import Testing
import TestSupport

private final class Commands: ChildFinding {
    let running = Mutex<[Int32: [Int32]]>([:])
    /// What was started by the session and is no command: a server for its tools, say.
    let others: Set<Int32> = [90]
    func children(of processID: Int32) -> [Int32] { running.withLock { $0[processID] ?? [] } }
    func wasStarted(_ processID: Int32, withArgumentContaining text: String) -> Bool { text == "/shell-snapshots/" && !others.contains(processID) }
}

struct CommandWatchTests {
    private let commands = Commands(), begin = DispatchTime.now(), turn = Date(timeIntervalSince1970: 1_798_383_855)
    private let link = URL(string: "claude://x")

    private func reading(_ activity: Session.Activity, since: Date? = nil) -> [FolderReading] {
        let session = Session(id: SessionID(source: .claude, value: "s"), name: "N", folder: URL(filePath: "/w"), activity: activity, since: since ?? turn, processID: 7, link: link, isBackground: true, profile: "work")
        return [FolderReading(sessions: [URL(filePath: "/7.json"): session], unreadable: [3], isClosed: true)]
    }
    private func activity(_ told: (readings: [FolderReading], next: DispatchTime?)) -> Session.Activity? { told.readings.first?.sessions.values.first?.activity }

    @Test func aSessionWithACommandIsInTheBackgroundAndElseTheSame() {
        var watch = CommandWatch(commands)
        commands.running.withLock { $0 = [7: [90, 50, 51]] }
        let told = watch.follow(reading(.idle), at: begin)
        #expect(told.readings == reading(.background) && told.next == nil, "the system tells of the end")
        #expect(watch.running == [50, 51])
    }

    @Test(arguments: [[Int32](), [90]]) func withoutACommandItIsIdleAtOnce(children: [Int32]) {
        var watch = CommandWatch(commands)
        commands.running.withLock { $0 = [7: children] }
        let told = watch.follow(reading(.idle), at: begin)
        #expect(told.readings == reading(.idle) && told.next == nil && watch.running.isEmpty)
    }

    /// Its commands are looked for only where they change anything.
    @Test(arguments: [Session.Activity.working, .waiting, .background, .unknown]) func whatClaudeSaysItselfStands(said: Session.Activity) {
        var watch = CommandWatch(commands)
        commands.running.withLock { $0 = [7: [50]] }
        #expect(watch.follow(reading(said), at: begin).readings == reading(said) && watch.running.isEmpty)
    }

    @Test func afterTheCommandClaudeHasAMomentToGoOn() {
        var watch = CommandWatch(commands)
        commands.running.withLock { $0 = [7: [50]] }
        _ = watch.follow(reading(.idle), at: begin)
        commands.running.withLock { $0 = [:] }
        let ended = begin + .seconds(60), told = watch.follow(reading(.idle), at: ended)
        #expect(activity(told) == .background && told.next == ended + CommandWatch.grace && watch.running.isEmpty)
        let between = watch.follow(reading(.idle), at: ended + .seconds(2))
        #expect(activity(between) == .background && between.next == ended + CommandWatch.grace, "a look between does not make it longer")
        let last = watch.follow(reading(.idle), at: ended + CommandWatch.grace)
        #expect(activity(last) == .idle && last.next == nil)
        #expect(activity(watch.follow(reading(.idle), at: ended + .seconds(9))) == .idle)
    }

    @Test func aTurnThatFollowedIsDoneAtItsEnd() {
        var watch = CommandWatch(commands)
        commands.running.withLock { $0 = [7: [50]] }
        _ = watch.follow(reading(.idle), at: begin)
        commands.running.withLock { $0 = [:] }
        #expect(activity(watch.follow(reading(.idle, since: turn + 3), at: begin + .seconds(1))) == .idle, "a short turn that no look has seen")
        commands.running.withLock { $0 = [7: [50]] }
        _ = watch.follow(reading(.idle), at: begin)
        _ = watch.follow(reading(.working), at: begin)
        commands.running.withLock { $0 = [:] }
        #expect(activity(watch.follow(reading(.idle), at: begin + .seconds(1))) == .idle)
    }

    @Test func aSecondCommandGoesOnWithoutAnEnd() {
        var watch = CommandWatch(commands)
        commands.running.withLock { $0 = [7: [50]] }
        _ = watch.follow(reading(.idle), at: begin)
        commands.running.withLock { $0 = [:] }
        _ = watch.follow(reading(.idle), at: begin + .seconds(1))
        commands.running.withLock { $0 = [7: [51]] }
        #expect(watch.follow(reading(.idle), at: begin + .seconds(2)).next == nil)
        commands.running.withLock { $0 = [:] }
        #expect(watch.follow(reading(.idle), at: begin + .seconds(20)).next == begin + .seconds(20) + CommandWatch.grace, "its time begins anew")
    }

    /// With real processes, one inside the other as Claude has them, and the system telling of the end.
    @Test(.timeLimit(.minutes(1))) func theEndOfARealCommandIsHeard() async throws {
        let home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString), sessions = home.appending(path: ".claude/sessions")
        try FileManager.default.createDirectory(at: sessions, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let claude = Process(), system = SystemProcessInspector()
        claude.executableURL = URL(filePath: "/bin/sh")
        // From files, so that this very process, which other tests take for a session, has no child with the mark.
        let snapshots = home.appending(path: "shell-snapshots"), file = snapshots.appending(path: "command.sh"), script = home.appending(path: "claude.sh")
        try FileManager.default.createDirectory(at: snapshots, withIntermediateDirectories: true)
        try Data("/bin/sleep 40\n:\n".utf8).write(to: file)
        try Data("/bin/sh '\(file.path)' &\n/bin/sleep 41 &\nwait\n/bin/sleep 42\n".utf8).write(to: script)
        claude.arguments = [script.path]
        try claude.run()
        defer { claude.terminate() }
        let id = claude.processIdentifier
        // A child that has just been started still has the arguments of its parent, and /bin/sh becomes another shell before it reads its file. What
        // it has started from there tells that it will change no more.
        var command: Int32 = 0
        #expect(await eventually {
            let children = system.children(of: id), marked = children.filter { system.wasStarted($0, withArgumentContaining: "/shell-snapshots/") }
            command = marked.first ?? 0
            return children.count == 2 && marked.count == 1 && system.children(of: command).count == 1
        })
        try Data(#"{"pid":\#(id),"sessionId":"s","cwd":"/w","status":"idle","statusUpdatedAt":1000}"#.utf8).write(to: sessions.appending(path: "\(id).json"))
        var updates = ClaudeSessionSource(home: home, hub: 0).reports().makeAsyncIterator()
        #expect(await updates.next()?.sessions.map(\.activity) == [.background])
        let ended = ContinuousClock.now
        for child in system.children(of: command) { kill(child, SIGTERM) }
        kill(command, SIGTERM)
        #expect(await updates.next()?.sessions.map(\.activity) == [.idle])
        #expect(ended.duration(to: .now) >= .seconds(4))
    }
}
