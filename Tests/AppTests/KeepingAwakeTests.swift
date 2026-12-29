import AgentsFeature
import Core
import Foundation
import KeepAwake
@testable import NotchHub
import Testing
import TestSupport

/// What the agents do, as the keeper of the Mac hears it.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct AgentWorkTests {
    private let shelf: ScratchSettings
    init() throws { shelf = try ScratchSettings() }

    private func session(_ activity: Session.Activity, on computer: String? = nil, isBackground: Bool = false) -> Session {
        Session(
            id: SessionID(source: AgentSource(name: "Claude", computer: computer), value: "a"), name: "a", folder: URL(filePath: "/work/shop"), activity: activity,
            since: .now, processID: 1, isBackground: isBackground
        )
    }

    private func isAtWork(_ session: Session?) async -> Bool {
        let store = AgentsStore {}
        await store.follow(ListSource(lists: [session.map { [$0] } ?? []], source: session?.id.source ?? .test))
        return store.isAtWork
    }

    @Test func onlyWhatGoesOnWithoutTheUserIsWork() async {
        for activity in [Session.Activity.working, .background] { #expect(await isAtWork(session(activity)), "\(activity)") }
        for activity in [Session.Activity.waiting, .idle, .unknown] { #expect(await !isAtWork(session(activity)), "\(activity)") }
        #expect(await !isAtWork(nil))
    }

    @Test func aSessionThatWasStoppedDoesNotWork() async {
        let store = AgentsStore {}, idle = session(.idle), stops = TurnStops(), stream = stops.stream()
        await store.follow(ListSource(lists: [[session(.working)]]))
        #expect(store.isAtWork)
        await store.follow(ListSource(lists: [[idle]]))
        stops.tell(TurnStop(session: idle.id, moment: idle.since, cause: .tooManyRequests))
        _ = stops.stream() // ends the first
        await store.follow(stream)
        #expect(store.rows.map(\.status) == [.stopped] && !store.isAtWork)
    }

    @Test func aServerAndASessionThatTheListLeavesOutCountAsWell() async {
        #expect(await isAtWork(session(.working, on: "dev-vm")))
        #expect(await isAtWork(session(.working, isBackground: true)))
    }

    @Test func aServerThatIsNotReachedAnyMoreIsNoWork() async {
        let store = AgentsStore {}, server = AgentSource(name: "Claude", computer: "dev-vm")
        await store.follow(ListSource([.sessions([session(.working, on: "dev-vm")]), .nothing], source: server))
        #expect(!store.isAtWork)
        await store.follow(ListSource(lists: [[session(.working, on: "dev-vm")]], source: server))
        store.forget(server)
        #expect(!store.isAtWork)
    }

    @Test func tellsEachChangeAndNothingWhileThePluginIsOff() async {
        let preferences = Preferences(shelf.defaults), running = RunningSessions(), store = AgentsStore {}
        var told: [Bool?] = []
        let work = AgentWork(running: running) { !preferences.pluginsOff.contains("agents") }
        let follow = Task { await work.follow { told.append($0) } }
        #expect(await eventually { told == [false] }, "at once, also before there is a list")
        running.sessions = store
        await store.follow(ListSource(lists: [[session(.working)]]))
        #expect(await eventually { told.last == true })
        await store.follow(ListSource(lists: [[session(.waiting)]]))
        #expect(await eventually { told.last == false })
        await store.follow(ListSource(lists: [[session(.working)]]))
        #expect(await eventually { told.last == true })
        preferences.pluginsOff = ["agents"]
        #expect(await eventually { told.last == .some(nil) }, "what the list said last is not true any more")
        let anew = AgentsStore {}
        preferences.pluginsOff = []
        running.sessions = anew
        #expect(await eventually { told.last == false })
        preferences.pluginsOff = ["load"]
        try? await Task.sleep(for: .milliseconds(20))
        #expect(told.last == false, "another plugin is none of its business")
        follow.cancel()
        await follow.value
    }

    /// The whole way, but for the Mac itself.
    @Test func theChoiceOfTheSettingsAndTheSessionsKeepTheMacAwake() async {
        let preferences = Preferences(shelf.defaults), running = RunningSessions(), store = AgentsStore {}, blocker = FakeBlocker()
        preferences.keepAwake = .whileWorking
        running.sessions = store
        await store.follow(ListSource(lists: [[session(.working)]]))
        let keeper = AwakeKeeper(preferences.keepAwake, save: { preferences.keepAwake = $0 }, power: FakePower(), work: AgentWork(running: running) { true }, blocker: blocker)
        let follow = Task { await keeper.follow() }
        #expect(await eventually { blocker.standing == ["Notch Hub: an agent is at work"] })
        keeper.choice = .off
        #expect(blocker.standing.isEmpty && Preferences(shelf.defaults).keepAwake == .off)
        follow.cancel()
        await follow.value
    }

    @Test func theKeeperOfThisMacBeginsAsTheSettingsHaveItAndKeepsWhatIsChosen() {
        let preferences = Preferences(shelf.defaults)
        preferences.keepAwake = .always
        let keeper = AwakeKeeper(preferences, RunningSessions()) // it does not run, so it takes nothing
        #expect(keeper.choice == .always && !keeper.state.isHeld)
        keeper.choice = .whileWorking
        #expect(preferences.keepAwake == .whileWorking)
    }
}
