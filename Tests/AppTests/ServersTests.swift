@testable import AgentsFeature
import AppKit
@testable import ClaudeAdapter
@testable import CodexAdapter
import Core
import Foundation
@testable import NotchHub
@testable import RemoteHosts
import SSHLine
import Testing
import TestSupport

/// Does to a server what a test says, when it says so.
@MainActor
final class FakeInstaller: RemoteInstaller {
    private(set) var asked: [String] = []
    private var waiting: [CheckedContinuation<SetUpFailure?, Never>] = []

    func setUp(_ host: RemoteHost) async -> SetUpFailure? { await ask("set up \(host.name)") }
    func remove(_ host: RemoteHost) async -> SetUpFailure? { await ask("remove \(host.name)") }

    private func ask(_ what: String) async -> SetUpFailure? {
        asked.append(what)
        return await withCheckedContinuation { waiting.append($0) }
    }

    /// Ends the first that is under way.
    func end(_ failure: SetUpFailure? = nil) async {
        _ = await eventually { !waiting.isEmpty }
        waiting.removeFirst().resume(returning: failure)
    }
}

@MainActor
final class ServerDesk {
    private let settings = try! ScratchSettings()
    var defaults: UserDefaults { settings.defaults }
    let installer = FakeInstaller()
    let store: ServerStore

    init() { store = ServerStore(Preferences(settings.defaults), installer: installer) }

    var remembered: [Server] { Preferences(defaults).servers }
}

let devVM = RemoteHost("dev-vm")!, buildVM = RemoteHost("build-vm")!

@MainActor @Suite(.timeLimit(.minutes(1)))
struct ServerStoreTests {
    private let desk = ServerDesk()
    private var store: ServerStore { desk.store }

    @Test func oneThatIsAddedIsSetUpAndThenConnectedTo() async {
        #expect(store.all.isEmpty && store.wanted.isEmpty)
        store.setUp(devVM)
        #expect(store.steps[devVM] == .settingUp && store.wanted.isEmpty && desk.remembered == [Server(host: devVM)], "something may be on it from now on")
        store.setUp(devVM)
        store.remove(devVM)
        store.keep(devVM)
        #expect(store.steps == [devVM: .settingUp])
        await desk.installer.end()
        #expect(await eventually { store.wanted == [devVM] })
        #expect(store.steps.isEmpty && desk.installer.asked == ["set up dev-vm"], "one thing at a time")
        store.setUp(devVM)
        await desk.installer.end()
        #expect(await eventually { store.wanted == [devVM] })
        #expect(store.all.count == 1)
    }

    @Test func aFailureStaysUntilItIsTriedAgain() async {
        store.setUp(devVM)
        await desk.installer.end(.noAgent)
        #expect(await eventually { store.steps[devVM] == .notSetUp(.noAgent) })
        #expect(store.wanted.isEmpty && store.all.count == 1)
        store.setUp(devVM)
        #expect(store.steps[devVM] == .settingUp)
        await desk.installer.end()
        #expect(await eventually { store.wanted == [devVM] })
    }

    /// The one agent works: it would be of no use to wait for the other.
    @Test func whatLacksAPartIsConnectedToAllTheSame() async {
        store.setUp(devVM)
        await desk.installer.end(.without(["Codex"]))
        #expect(await eventually { store.steps[devVM] == .notSetUp(.without(["Codex"])) })
        #expect(store.wanted == [devVM])
        store.remove(devVM)
        #expect(store.wanted.isEmpty)
        await desk.installer.end(.plugin(["Codex"]))
        #expect(await eventually { store.steps[devVM] == .notRemoved(.plugin(["Codex"])) })
        #expect(store.wanted.isEmpty)
    }

    @Test func oneIsOffWithoutBeingForgotten() async {
        for host in [devVM, buildVM] {
            store.setUp(host)
            await desk.installer.end()
        }
        #expect(await eventually { store.wanted == [devVM, buildVM] })
        store.turn(devVM, on: false)
        store.turn(RemoteHost("nobody")!, on: true)
        #expect(store.wanted == [buildVM] && desk.remembered.map(\.isOn) == [false, true] && desk.remembered.map(\.host) == [devVM, buildVM])
        store.turn(devVM, on: true)
        #expect(store.wanted == [devVM, buildVM])
    }

    @Test func oneIsForgottenWhenNothingIsLeftThere() async {
        store.remove(devVM)
        #expect(desk.installer.asked.isEmpty, "it is in no list")
        store.setUp(devVM)
        await desk.installer.end()
        #expect(await eventually { store.steps.isEmpty })
        store.remove(devVM)
        #expect(store.steps[devVM] == .removing && store.wanted.isEmpty && store.all.count == 1)
        await desk.installer.end(.unreachable(nil))
        #expect(await eventually { store.steps[devVM] == .notRemoved(.unreachable(nil)) })
        #expect(desk.remembered.count == 1 && store.wanted.isEmpty, "the user has to be told first")
        store.keep(devVM)
        #expect(store.wanted == [devVM])

        store.remove(devVM)
        await desk.installer.end()
        #expect(await eventually { store.all.isEmpty && store.steps.isEmpty })
        #expect(desk.remembered.isEmpty)
    }

    @Test func oneThatIsGoneMayBeForgottenAllTheSame() async {
        store.setUp(devVM)
        await desk.installer.end(.unreachable(nil))
        #expect(await eventually { store.steps[devVM] == .notSetUp(.unreachable(nil)) })
        store.forget(devVM)
        #expect(store.all.isEmpty && store.steps.isEmpty && desk.remembered.isEmpty)
    }

    /// There is no such computer, or nothing was put on it: to ask it, and to warn of files there, would be nonsense.
    @Test(arguments: [.unreachable(.unknownName), .unreachable(nil), .unknownSystem, .unknownMachine, .noAgent] as [SetUpFailure])
    func oneThatNothingWasPutOnIsRemovedAtOnce(failure: SetUpFailure) async {
        for _ in 1...2 { // also when it was tried again
            store.setUp(devVM)
            #expect(desk.remembered.map(\.mayHoldOurs) == [true], "the app may end now")
            await desk.installer.end(failure)
            #expect(await eventually { store.steps[devVM] == .notSetUp(failure) })
            #expect(desk.remembered.map(\.mayHoldOurs) == [false])
        }
        store.remove(devVM)
        #expect(store.all.isEmpty && store.steps.isEmpty && desk.remembered.isEmpty && desk.installer.asked == ["set up dev-vm", "set up dev-vm"])
    }

    @Test(arguments: [.broken, .folder, .helper, .plugin(["Codex"]), .without(["Codex"]), .tooLong, .unclear] as [SetUpFailure])
    func whatIsUncertainCountsAsBeingThere(failure: SetUpFailure) async {
        store.setUp(devVM)
        await desk.installer.end(failure)
        #expect(await eventually { store.steps[devVM] == .notSetUp(failure) })
        store.remove(devVM)
        #expect(store.steps[devVM] == .removing && desk.remembered.map(\.mayHoldOurs) == [true])
        await desk.installer.end()
    }

    @Test func whatWasThereOnceIsNotForgottenByAFailure() async {
        store.setUp(devVM)
        await desk.installer.end()
        #expect(await eventually { store.steps.isEmpty })
        store.setUp(devVM)
        await desk.installer.end(.unreachable(nil))
        #expect(await eventually { store.steps[devVM] == .notSetUp(.unreachable(nil)) })
        #expect(desk.remembered.map(\.mayHoldOurs) == [true])
    }

    @Test func oneThatWasCancelledOrReachedMayHoldSomething() async {
        store.setUp(devVM)
        store.cancel(devVM)
        await desk.installer.end(.unreachable(nil))
        #expect(await eventually { store.steps.isEmpty })
        #expect(desk.remembered.map(\.mayHoldOurs) == [true])
        store.setUp(buildVM)
        await desk.installer.end(.unreachable(nil))
        #expect(await eventually { desk.remembered.map(\.mayHoldOurs) == [true, false] })
        store.reached(buildVM)
        store.reached(RemoteHost("nobody")!)
        #expect(desk.remembered.map(\.mayHoldOurs) == [true, true])
    }

    /// As 0.5.1 wrote them.
    @Test func thoseOfAnEarlierHubAreRead() {
        desk.defaults.set(Data(#"[{"host":"dev-vm","isOn":false},{"isOn":true,"host":"dev@build-vm"}]"#.utf8), forKey: "servers")
        #expect(desk.remembered == [Server(host: devVM, isOn: false, mayHoldOurs: true), Server(host: RemoteHost("dev@build-vm")!)])
    }

    @Test func whatIsCancelledIsNoFailure() async {
        store.setUp(devVM)
        store.cancel(devVM)
        store.cancel(buildVM)
        await desk.installer.end(.tooLong)
        #expect(await eventually { store.steps.isEmpty })
        #expect(store.wanted == [devVM])
        store.remove(devVM)
        store.cancel(devVM)
        await desk.installer.end()
        #expect(await eventually { store.steps.isEmpty })
        #expect(store.all.count == 1, "nobody is sure that it was removed")
    }

    @Test func onlyThoseThatAreNotInTheListAreToChooseFrom() async {
        #expect(store.others(of: [devVM, buildVM]) == [devVM, buildVM])
        store.setUp(devVM)
        #expect(store.others(of: [devVM, buildVM]) == [buildVM])
        await desk.installer.end()
    }

    @Test func aNameIsReadAsItIsTyped() {
        desk.store.setUp(devVM)
        #expect(store.read(" build-vm\n") == .new(buildVM) && store.read("dev-vm") == .known)
        for typed in ["", " ", "-oProxyCommand=x", "dev vm", "ssh dev-vm", "dev;vm"] { #expect(store.read(typed) == .noName, "\(typed)") }
    }

    @Test func whatMakesNoSenseIsNoServer() {
        for odd in ["[{\"host\":\"-x\",\"isOn\":true}]", "{}", ""] {
            desk.defaults.set(Data(odd.utf8), forKey: "servers")
            #expect(desk.remembered.isEmpty)
        }
        desk.defaults.set("dev-vm", forKey: "servers")
        #expect(desk.remembered.isEmpty)
    }
}

@MainActor @Suite(.timeLimit(.minutes(1)))
struct ServerConnectionsTests {
    @Observable final class Wish { var hosts: Set<RemoteHost> = [] }

    @MainActor final class Log {
        var lines: [String] = []
        var tells: [RemoteHost: @Sendable (RemoteState) -> Void] = [:]
        /// Those that end by themselves when they are told of a final state.
        var isDone: Set<RemoteHost> = []
        /// How long one takes to end.
        var isSlow = false
        var live = 0, most = 0

        func connect(_ host: RemoteHost, _ tell: @escaping @Sendable (RemoteState) -> Void) async {
            lines.append("open \(host.name)")
            (live, tells[host]) = (live + 1, tell)
            most = max(most, live)
            while !Task.isCancelled, !isDone.contains(host) { try? await Task.sleep(for: .milliseconds(1)) }
            while isSlow { await Task.yield() }
            live -= 1
            lines.append("close \(host.name)")
        }
    }

    private let wish = Wish(), log = Log(), connections = ServerConnections()

    private func start() -> Task<Void, Never> { Task { await connections.follow({ wish.hosts }) { await log.connect($0, $1) } } }

    @Test func keepsUpThoseThatAreWantedAndNoOther() async throws {
        let running = start()
        try? await Task.sleep(for: .milliseconds(30))
        #expect(log.lines.isEmpty, "nobody has added one")
        wish.hosts = [devVM]
        #expect(await eventually { log.lines == ["open dev-vm"] })
        log.tells[devVM]?(.connected)
        #expect(await eventually { connections.states == [devVM: .connected] })
        wish.hosts = [devVM, buildVM]
        #expect(await eventually { log.lines == ["open dev-vm", "open build-vm"] })
        wish.hosts = [buildVM]
        #expect(await eventually { log.lines.last == "close dev-vm" && connections.states[devVM] == nil })
        running.cancel()
        try #require(await eventually { log.live == 0 }) // or the next line would wait for ever
        await running.value
        #expect(log.lines.count == 4 && log.live == 0 && connections.states.isEmpty)
    }

    @Test func oneThatHasEndedByItselfKeepsItsStateUntilItIsAskedForAnew() async {
        let running = start()
        defer { running.cancel() }
        wish.hosts = [devVM]
        #expect(await eventually { log.live == 1 })
        log.tells[devVM]?(.takenOver)
        log.isDone = [devVM]
        #expect(await eventually { log.live == 0 && connections.states[devVM] == .takenOver })
        try? await Task.sleep(for: .milliseconds(30))
        #expect(log.lines.count == 2 && connections.states[devVM] == .takenOver, "not by itself")
        log.isDone = []
        connections.retry(devVM)
        #expect(await eventually { log.lines == ["open dev-vm", "close dev-vm", "open dev-vm"] })
    }

    /// Off and on again at once: the first is still ending.
    @Test func thereAreNeverTwoOfOneServer() async {
        let running = start()
        defer { running.cancel() }
        wish.hosts = [devVM]
        #expect(await eventually { log.live == 1 })
        log.isSlow = true
        for _ in 0..<3 {
            wish.hosts = []
            try? await Task.sleep(for: .milliseconds(10))
            wish.hosts = [devVM]
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(log.lines == ["open dev-vm"])
        log.isSlow = false
        #expect(await eventually { log.lines == ["open dev-vm", "close dev-vm", "open dev-vm"] })
        #expect(log.most == 1)
    }
}

@MainActor
struct ServerFaceTests {
    private let server = Server(host: devVM)

    private func face(_ step: ServerStore.Step? = nil, _ state: RemoteState? = nil) -> ServerFace { ServerFace(server, step, state) }

    @Test func nothingIsConnectedWhileSessionsIsOff() {
        func face(_ step: ServerStore.Step? = nil, isOn: Bool = true) -> [String?] {
            let face = ServerFace(Server(host: devVM, isOn: isOn), step, nil, isSessionsOn: false)
            return [face.detail, face.action?.rawValue]
        }
        #expect(face() == ["Off, as Sessions is.", nil] && face(isOn: false) == ["Off.", nil])
        #expect(face(.removing) == ["Removing…", "Cancel"] && face(.notSetUp(.noAgent)) == [SetUpFailure.noAgent.words, nil])
        #expect(face(.notSetUp(.without(["Codex"]))) == ["Off, as Sessions is. Codex did not take the change there.", nil])
    }

    /// What `ssh` says is one thing, what the person can do about it another.
    @Test func anObstacleSaysWhatToDo() {
        #expect(Obstacle.unknownName.words == "This name is not found. Is it spelled right, and are you online?" && Obstacle.noNetwork.words == "This Mac has no network.")
        #expect(Obstacle.closed.words == "It is there, but takes no ssh. On a Mac turn on Remote Login." && Obstacle.refused.words.contains("ssh-add"))
        #expect(Obstacle.noPlace.words == "It let you in, but the folder ~/.notch-hub cannot be used there.")
    }

    @Test func eachStateHasItsWordsAndOnlySomeAButton() {
        let states: [RemoteState?] = [.connected, .unreachable(nil), .needsSettingUp, .takenOver, .connecting, .outdated] + Obstacle.allCases.map { .unreachable($0) }
        #expect(states.map { face(nil, $0).action } == [nil, nil, .setUp, .connect, nil, .update] + Obstacle.allCases.map { _ in nil })
        #expect(Set(states.map { face(nil, $0).detail }).count == states.count && face() == face(nil, .connecting) && face() == face(nil, .off))
        #expect(ServerFace(Server(host: devVM, isOn: false), nil, .connected).detail == "Off.")
    }

    @Test func theLightTellsAtAGlanceWhetherSomethingIsToBeDone() {
        let states: [RemoteState?] = [.connected, .outdated, .needsSettingUp, .takenOver, .unreachable(nil), .connecting, .off, nil]
        #expect(states.map { face(nil, $0).light } == [.good, .attention, .attention, .attention, .broken, .underWay, .underWay, .underWay])
        #expect([ServerStore.Step.settingUp, .removing, .notSetUp(.broken), .notRemoved(.broken)].map { face($0, .connected).light } == [.underWay, .underWay, .broken, .broken])
        #expect(ServerFace(Server(host: devVM, isOn: false), nil, .connected).light == .off && ServerFace(server, nil, .connected, isSessionsOn: false).light == .off)
        let partial = ServerStore.Step.notSetUp(.without(["Codex"]))
        #expect(face(partial, .connected).light == .attention && face(partial, .unreachable(nil)).light == .broken, "a part is missing, but never better than the rest")
    }

    @Test func aStepSpeaksBeforeTheState() {
        #expect(face(.settingUp, .connected) == face(.settingUp) && face(.settingUp).action == .cancel && face(.removing).action == .cancel)
        let failures: [SetUpFailure] = [.unreachable(nil), .broken, .unknownSystem, .unknownMachine, .noAgent, .folder, .helper, .plugin(["Codex"]), .plugin(["Claude Code", "Codex"]), .tooLong, .unclear] + Obstacle.allCases.map { .unreachable($0) }
        for failure in failures {
            #expect(face(.notSetUp(failure), .connected).action == .setUp && face(.notRemoved(failure)).action == nil)
            #expect(face(.notSetUp(failure)).detail == failure.words && [".", "?"].contains(failure.words.last))
        }
        #expect(Set(failures.map(\.words)).count == failures.count)
    }

    @Test func whatLacksAPartTellsHowItStandsAndWhatIsMissing() {
        let step = ServerStore.Step.notSetUp(.without(["Codex"]))
        #expect(face(step, .connected) == face(.notSetUp(.without(["Codex"])), .connected) && face(step, .connected).detail == "Connected. Codex did not take the change there.")
        #expect(face(step, .connected).action == .setUp && face(step, .takenOver).action == .connect)
    }
}

/// One server through the engine to the list, with a program in the place of `ssh` that says what a helper would.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct ServedServerTests {
    private let folder: ScratchFolder
    private let engine = RequestEngine(), sessions = AgentsStore {}
    private let there = AgentSource(name: "Claude", computer: "dev-vm")

    init() throws { folder = try ScratchFolder() }

    private func ssh(_ frames: [RemoteFrame]) throws -> SSHProgram {
        try (Data("Welcome!\n\nnotch-hub:helper=\(HelperStart.newest)\n".utf8) + frames.compactMap(\.bytes).joined()).write(to: folder.file("frames"))
        let program = folder.file("ssh")
        try Data("#!/bin/sh\ncat '\(folder.file("frames").path)'\n(while kill -0 $$ && ! test -f '\(folder.file("more").path)'; do sleep 0.05; done; cat '\(folder.file("more").path)') &\ncat > '\(folder.file("told").path)'\n".utf8).write(to: program)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: program.path)
        return SSHProgram(program: program, environment: ["PATH": "/usr/bin:/bin"])
    }

    private var frames: [RemoteFrame] {
        let ask = Data(#"{"hook_event_name":"PermissionRequest","session_id":"s","cwd":"/home/dev/shop","tool_name":"Bash","tool_input":{"command":"ls"}}"#.utf8)
        return [
            RemoteFrame(kind: .hello, payload: Data("/home/dev".utf8)),
            list(#"{"pid":7,"sessionId":"s","cwd":"/home/dev/shop","status":"waiting","procStart":"5000"}"#),
            RemoteFrame(kind: .request, id: Data("0123456789abcdef".utf8), payload: Data("CLAUDE_CODE_ENTRYPOINT=cli\0\0".utf8) + ask),
        ]
    }

    /// One session, and a clock that has only begun to run.
    private func list(_ file: String) -> RemoteFrame {
        RemoteFrame(kind: .sessions, payload: Data(count: 8) + Data([0, 0, 0, 7, 0, 0, 0, 0, 0, 0, 0, 0x13, 0x88, 0, 0, 0, UInt8(file.utf8.count)]) + Data(file.utf8))
    }

    private var told: Data { (try? Data(contentsOf: folder.file("told"))) ?? Data() }

    private func start(_ ssh: SSHProgram) -> Task<Void, Never> { Task { await engine.serve(devVM, over: SSHLines(ssh), sessions) { _ in } } }

    /// The plugin for this Mac has no part in it: the engine was not even started.
    @Test func bringsItsSessionsAndRequestsAndTakesThemWithIt() async throws {
        for need in [AnsweringGate.Need.wanted, .drawn, .shown] { engine.gate.set(need, true) }
        #expect(await eventually(tries: 20_000) { await engine.broker.isAccepting })
        let running = start(try ssh(frames))
        var cards: [RequestCard] = []
        for await now in await engine.broker.snapshots() where !now.isEmpty { cards = now; break }
        let card = try #require(cards.first)
        #expect(card.request.source == there && card.request.folder == "~/shop" && card.request.parts.map(\.text) == ["ls"])
        #expect(await eventually(tries: 20_000) { sessions.rows.map(\.place) == ["shop · dev-vm"] })
        try await Task.sleep(for: .milliseconds(100))
        #expect(sessions.rows.count == 1 && !told.contains(RemoteFrame.Kind.letGo.rawValue), "it stands until it is turned off")
        running.cancel()
        await running.value
        #expect(sessions.rows.isEmpty)
        #expect(await engine.broker.decide(card.id, .allow) == .gone)
    }

    /// Two agents on one server: neither list says anything of the other, and each is asked by its own rules.
    @Test(arguments: [true, false])
    func whatIsOfOneAgentLeavesTheOtherAlone(isCodexOver: Bool) async throws {
        for need in [AnsweringGate.Need.wanted, .drawn, .shown] { engine.gate.set(need, true) }
        #expect(await eventually(tries: 20_000) { await engine.broker.isAccepting })
        // A file of that name here says that Codex reviews it itself. It is none of there.
        let record = folder.file("rollout-a.jsonl")
        try Data((#"{"type":"turn_context","payload":{"turn_id":"t","approvals_reviewer":"auto_review"}}"# + "\n").utf8).write(to: record)
        let ask = #"{"hook_event_name":"PermissionRequest","session_id":"c","turn_id":"t","transcript_path":"\#(record.path)","cwd":"/home/dev/shop","tool_name":"Bash","tool_input":{"command":"pwd","sandbox_permissions":"require_escalated"}}"#
        let codex = [held(#"{"id":"c","cwd":"/home/dev/site","source":"cli","since":"1970-01-01T00:00:00.000Z"}"#),
                     RemoteFrame(kind: .request, id: Data("fedcba9876543210".utf8), payload: Data("NOTCH_AGENT=codex\0\0\(ask)".utf8))]
        let running = start(try ssh(frames + codex))
        var cards: [RequestCard] = []
        for await now in await engine.broker.snapshots() where now.count == 2 { cards = now; break }
        #expect(cards.map(\.request.source) == [there, AgentSource(name: "Codex", computer: "dev-vm")] && cards.map(\.request.folder) == ["~/shop", "~/shop"])
        #expect(await eventually(tries: 20_000) { Set(sessions.rows.map(\.place)) == ["shop · Claude on dev-vm", "site · Codex on dev-vm"] })

        // One of them has no session any more. That of Codex says nothing of its question.
        let over = isCodexOver ? held(nil) : RemoteFrame(kind: .sessions, payload: Data(count: 8))
        try over.bytes?.write(to: folder.file("more"), options: .atomic)
        #expect(await eventually(tries: 20_000) { sessions.rows.map(\.place) == [isCodexOver ? "shop · dev-vm" : "site · dev-vm"] })
        for await now in await engine.broker.snapshots() {
            #expect(now.map(\.id) == (isCodexOver ? cards : [cards[1]]).map(\.id))
            break
        }
        running.cancel()
        await running.value
        #expect(sessions.rows.isEmpty)
        for card in cards { #expect(await engine.broker.decide(card.id, .allow) == .gone) }
    }

    /// One session of a process in a terminal, or none.
    private func held(_ session: String?, works: Bool = true) -> RemoteFrame {
        let process = Data([0, 1, 0, 0, 0, 9, 1] + [UInt8](repeating: 0, count: 8))
        return RemoteFrame(kind: .heldSessions, payload: Data(count: 8) + process + (session.map { Data([0, 0, 0, 9, works ? 1 : 0, 0, 0, 0, UInt8($0.utf8.count)]) + Data($0.utf8) } ?? Data()))
    }

    /// The broker looks on, as it does at the sessions of this Mac: answered in the terminal there, the card says so.
    @Test func aSessionThatGoesOnTakesItsQuestionBack() async throws {
        for need in [AnsweringGate.Need.wanted, .drawn, .shown] { engine.gate.set(need, true) }
        #expect(await eventually { await engine.broker.isAccepting })
        let running = start(try ssh(frames))
        defer { running.cancel() }
        for await now in await engine.broker.snapshots() where !now.isEmpty { break }
        #expect(await eventually(tries: 20_000) { sessions.rows.map(\.status) == [.waiting] })
        try list(#"{"pid":7,"sessionId":"s","cwd":"/home/dev/shop","status":"busy","statusUpdatedAt":60000,"procStart":"5000"}"#).bytes?.write(to: folder.file("more"), options: .atomic)
        for await now in await engine.broker.snapshots() where now.map(\.kind) == [.notice(.checkInAgent)] { break }
    }

    /// A turn there that no list has told of, and that its hook says was stopped. The gate has no part in it.
    @Test func oneThatWasStoppedThereIsShownSo() async throws {
        let listening = Task { [engine, sessions] in await sessions.follow(engine.stops.stream()) }
        let idle = #"{"pid":7,"sessionId":"s","cwd":"/home/dev/shop","status":"idle","statusUpdatedAt":1,"procStart":"5000"}"#
        let running = start(try ssh([frames[0], list(idle), RemoteFrame(kind: .notice, payload: Data(#"{"session_id":"s","error":"billing_error"}"#.utf8))]))
        #expect(await eventually(tries: 20_000) { sessions.rows.map(\.status) == [.stopped] })
        #expect(sessions.rows.first?.reason == "Billing" && sessions.rows.first?.session.id.source == there)
        for task in [running, listening] {
            task.cancel()
            await task.value
        }
    }

    /// It works in the list that came first, and the next one has its end: between the two its hook has told.
    @Test(arguments: [(#"user"#, nil), ("other", .stopped)] as [(String, SessionRow.Status?)]) func oneThatWasBrokenOffThereIsNeverDone(by: String, status: SessionRow.Status?) async throws {
        let listening = Task { [engine, sessions] in await sessions.follow(engine.stops.stream()) }
        func session(_ status: String, _ since: Int) -> RemoteFrame {
            list(#"{"pid":7,"sessionId":"s","cwd":"/home/dev/shop","status":"\#(status)","statusUpdatedAt":\#(since),"procStart":"5000"}"#)
        }
        let running = start(try ssh([frames[0], session("busy", 1)]))
        #expect(await eventually(tries: 20_000) { sessions.rows.map(\.status) == [.working] })
        let word = RemoteFrame(kind: .notice, payload: Data(#"{"interrupted_in":"s","by":"\#(by)"}"#.utf8))
        try (#require(word.bytes) + #require(session("idle", 2).bytes)).write(to: folder.file("more"), options: .atomic)
        #expect(await eventually(tries: 20_000) { sessions.all.map(\.activity) == [.idle] })
        #expect(sessions.rows.map(\.status) == [status].compactMap(\.self))
        for task in [running, listening] {
            task.cancel()
            await task.value
        }
    }

    /// Codex has no such hook: its own file says it, and the helper tells it with the list.
    @Test func aTurnOfCodexThatWasStoppedThereIsShownSo() async throws {
        let listening = Task { [engine, sessions] in await sessions.follow(engine.stops.stream()) }
        func codex(_ since: String, _ more: String, works: Bool) -> RemoteFrame {
            held(#"{"id":"c","cwd":"/home/dev/site","source":"cli","since":"1970-01-01T00:00:\#(since).000Z"\#(more),"command":0}"#, works: works)
        }
        let running = start(try ssh([frames[0], codex("00", "", works: true)]))
        #expect(await eventually(tries: 20_000) { sessions.rows.map(\.status) == [.working] })
        try codex("05", #","stopped":"billing""#, works: false).bytes?.write(to: folder.file("more"), options: .atomic)
        #expect(await eventually(tries: 20_000) { sessions.rows.map(\.status) == [.stopped] })
        #expect(sessions.rows.first?.reason == "Billing" && sessions.rows.first?.session.id.source == AgentSource(name: "Codex", computer: "dev-vm"))
        for task in [running, listening] {
            task.cancel()
            await task.value
        }
    }

    /// How it works is known for as long as it is heard of.
    @Test func howASessionWorksThereIsKnownWhileItIsConnected() async throws {
        let id = SessionID(source: there, value: "s")
        let running = start(try ssh([frames[0], RemoteFrame(kind: .notice, payload: Data("junk".utf8)), RemoteFrame(kind: .notice, payload: Data(#"{"worked_in":"s","mode":"auto"}"#.utf8))]))
        #expect(await eventually(tries: 20_000) { engine.modes.last(of: id)?.mode == .auto })
        running.cancel()
        await running.value
        #expect(engine.modes.last(of: id) == nil)
    }

    /// It waits until the helper tells of what follows a yes, or is not heard of any more.
    @Test(arguments: [true, false]) func codexThereIsSeenWaiting(isAnswered: Bool) async throws {
        let ask = #"{"hook_event_name":"PermissionRequest","session_id":"c","cwd":"/home/dev/shop","tool_name":"Bash","tool_input":{"command":"pwd"}}"#
        let begun = #"{"id":"c","cwd":"/home/dev/site","source":"cli","since":"1970-01-01T00:00:00.000Z","command":"#
        let asking = RemoteFrame(kind: .request, id: Data("fedcba9876543210".utf8), payload: Data("NOTCH_AGENT=codex\0\0\(ask)".utf8))
        let running = start(try ssh([frames[0], held(begun + "0}"), asking]))
        #expect(await eventually(tries: 20_000) { sessions.rows.map(\.status) == [.waiting] })
        if isAnswered {
            try held(begun + "60000}").bytes?.write(to: folder.file("more"), options: .atomic) // a minute later by the clock there
            #expect(await eventually(tries: 20_000) { sessions.rows.map(\.status) == [.working] })
        }
        running.cancel()
        await running.value
        #expect(engine.asks.waiting(SessionID(source: AgentSource(name: "Codex", computer: "dev-vm"), value: "c"), signs: []) == nil)
    }

    /// Whoever has turned answering off is not asked for a server either.
    @Test func aShutGateSendsItsRequestsBack() async throws {
        engine.gate.set(.wanted, false)
        let running = start(try ssh(frames))
        defer { running.cancel() }
        #expect(await eventually(tries: 20_000) { told.contains(RemoteFrame.Kind.letGo.rawValue) && sessions.rows.count == 1 })
        for await now in await engine.broker.snapshots() { #expect(now.isEmpty); break }
    }

    @Test func withoutTheHelpersThereAreNoServers() throws {
        let home = try ScratchHome(), desk = ServerDesk()
        for file in ["Hub.app/Contents/Info.plist", "remote/x86_64/notch-remote", "remote/aarch64/notch-remote"] { try home.write(file) }
        let shelf = Shelf(of: try #require(Bundle(url: home.url.appending(path: "Hub.app"))))
        #expect(Servers(Preferences(desk.defaults), shelf: shelf) == nil)
        try home.write("remote/mac/notch-remote")
        #expect(Servers(Preferences(desk.defaults), shelf: shelf) != nil)
    }

    /// Whichever of them is there: the server is asked for each.
    @Test func aServerIsSetUpForEachAgent() async throws {
        let home = try ScratchHome(), desk = ServerDesk()
        for file in ["Hub.app/Contents/Info.plist", "remote/x86_64/notch-remote", "remote/aarch64/notch-remote", "remote/mac/notch-remote"] { try home.write(file) }
        let ssh = try home.write("ssh", "#!/bin/sh\nfor last; do :; done\nprintf '%s' \"$last\" > '\(home.url.path)/asked'\n")
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: ssh.path)
        let shelf = Shelf(of: try #require(Bundle(url: home.url.appending(path: "Hub.app"))))
        let store = try #require(Servers(Preferences(desk.defaults), shelf: shelf, ssh: SSHProgram(program: ssh, environment: ["PATH": "/usr/bin:/bin"]))).store
        store.setUp(devVM)
        #expect(await eventually(tries: 20_000) { store.steps[devVM] == .notSetUp(.unclear) })
        let asked = try String(contentsOf: home.url.appending(path: "asked"), encoding: .utf8)
        #expect(asked.contains("claude plugin list") && asked.contains("codex plugin list"))
    }

    /// From the list of servers to that of the sessions, and to the end of the app.
    @Test func allOfItTogether() async throws {
        let home = try ScratchHome(), desk = ServerDesk(), preferences = Preferences(desk.defaults)
        for file in ["Hub.app/Contents/Info.plist", "remote/x86_64/notch-remote", "remote/aarch64/notch-remote", "remote/mac/notch-remote"] { try home.write(file) }
        preferences.servers = [Server(host: devVM, mayHoldOurs: false)]
        let shelf = Shelf(of: try #require(Bundle(url: home.url.appending(path: "Hub.app")))), ssh = try ssh(frames)
        let servers = try #require(Servers(preferences, shelf: shelf, ssh: ssh))
        let running = Task { await servers.follow(answeredBy: engine, sessions) }
        #expect(await eventually(tries: 20_000) { sessions.rows.count == 1 && servers.connections.states == [devVM: .connected] })
        #expect(await eventually { preferences.servers.map(\.mayHoldOurs) == [true] }, "a helper is there, whoever has put it")
        servers.end()
        #expect(await eventually(tries: 20_000) { sessions.rows.isEmpty })
        running.cancel()
        await running.value
        #expect(servers.connections.states.isEmpty)
    }
}
