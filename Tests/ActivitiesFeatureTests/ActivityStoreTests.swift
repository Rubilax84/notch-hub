import Activities
@testable import ActivitiesFeature
@testable import HubKit
import HubStyle
@testable import NotchShell
import Testing
import TestSupport

@MainActor private final class Choices: ClientChoices {
    var said: [String: Bool] = [:]
    func isAllowed(_ client: Client) -> Bool? { said[client.id] }
    func set(_ client: Client, isAllowed: Bool) { said[client.id] = isAllowed }
}

private struct ClosedDoor: ClientDoor {
    func serve(_ answer: @escaping @Sendable (Client, ClientMessage) async -> ClientReply) async { try? await Task.sleep(for: .seconds(3600)) }
}

@MainActor private final class Clock { var now = ContinuousClock.now }

@MainActor struct ActivityStoreTests {
    private let choices = Choices(), clock = Clock(), changes = ModuleChanges(), store: ActivityStore
    private let farm = Client.signed(team: "T", identifier: "org.farm", name: "Print Farm"), script = Client.named("script")!
    private let stop = Activity(id: "a", title: "a", buttons: [("stop", "Stop")])!.buttons[0]

    init() {
        store = ActivityStore(door: ClosedDoor(), choices: choices, now: { [clock] in clock.now }) { [changes] in changes.tell() }
        choices.said[farm.id] = true
    }

    private var module: HubModule { .activities(store, changes: changes) }
    private func activity(_ id: String = "a", _ state: Activity.State = .working, _ progress: Double? = nil) -> Activity {
        Activity(id: id, title: "Stand", state: state, progress: progress, values: [("Left", "1 min")], buttons: [("stop", "Stop"), ("more", "More")])!
    }
    private func show(_ activity: Activity, of client: Client? = nil, for lifetime: Duration = .seconds(60)) async -> ClientReply {
        await store.answer(.show(activity, lifetime: lifetime), of: client ?? farm)
    }
    private func id(_ activity: String = "a", _ client: Client? = nil) -> ActivityBoard.Entry.ID { .init(client: (client ?? farm).id, activity: activity) }

    @Test(arguments: Activity.State.allCases)
    func keepsItsWordInEachState(state: Activity.State) async {
        #expect(ModuleContract.breaches(of: module) == [] && module.glance() == nil && module.section?.tiles().isEmpty == true)
        for progress in [nil, 0, 0.999, 1] as [Double?] {
            #expect(await show(activity("a", state, progress)) == .shown)
            #expect(ModuleContract.breaches(of: module) == [] && module.section?.tiles().count == 1)
        }
        #expect(module.glance()?.urgency == [.waiting: .waiting, .failed: .news, .working: .ongoing, .finished: .news][state])
        #expect(await ModuleContract.endsWhenCancelled(module))
        #expect(store.entries.isEmpty)
    }

    @Test func theFigureFitsBesideTheCamera() async {
        _ = await show(activity("a", .working, 0.829))
        #expect(store.glance?.text == "82%" && store.glance?.words == "Stand 82%" && store.glance?.label == "Print Farm, Stand, at work, 82%")
        _ = await show(activity("a", .working, 1))
        #expect(store.glance?.text == nil)
        _ = await show(activity("a", .finished, 1))
        #expect(store.glance?.words == "1 done")
    }

    @Test func theStripSaysWhatHappenedAndHowFarTheRestIs() async {
        _ = await show(activity("a", .working, 0.4))
        #expect(store.glance?.note == nil && store.glance?.progress?.share == 0.4)
        _ = await show(activity("b", .failed, 0.9))
        let failed = store.glance
        #expect(failed?.note?.title == "Stand" && failed?.note?.state == "Failed" && failed?.note?.stays == false && failed?.progress?.share == 0.4)
        _ = await show(activity("b", .working))
        _ = await show(activity("b", .failed))
        #expect(store.glance?.note != nil && store.glance?.note?.id != failed?.note?.id, "it has happened again")
        _ = await show(activity("c", .waiting))
        #expect(store.glance?.note?.stays == true)
    }

    @Test func whatHasHappenedLightsTheNotchUpUntilItIsSeen() async {
        _ = await show(activity("w", .working, 0.4))
        #expect(store.happenings.isEmpty && store.glance?.progress?.note == .init(id: "\(farm.id)/w", title: "Stand", state: "40%", color: Palette.sky, stays: true), "work is none")
        _ = await store.answer(.end(id: "w"), of: farm)
        for state in [Activity.State.finished, .failed, .waiting] { _ = await show(activity(state.rawValue, state)) }
        _ = await show(activity(), of: script)
        #expect(store.happenings.map(\.weight) == [.waiting, .failure, .news, .news] && store.happenings.map(\.color) == [Palette.orange, Palette.red, Palette.green, Palette.blue])
        let before = store.happenings
        _ = await show(activity("failed", .failed, 0.5))
        #expect(store.happenings == before, "told again")
        _ = await show(activity("failed", .working))
        _ = await show(activity("failed", .failed))
        #expect(store.happenings.map(\.what) == before.map(\.what) && store.happenings[1].time != before[1].time, "it has failed again")
        #expect(ModuleContract.breaches(of: module) == [])
        store.seen()
        #expect(store.happenings.map(\.weight) == [.waiting])
    }

    @Test func theNumberSaysHowManyStandAsTheOneThatIsNamed() async {
        for id in ["a", "b"] { _ = await show(activity(id, .failed, 0.5)) }
        _ = await show(activity("c", .finished))
        #expect(store.glance?.text == "2" && store.glance?.words == "2 failed" && store.glance?.note?.state == "Failed" && store.glance?.note?.color == Palette.rose)
        _ = await store.answer(.end(id: "c"), of: farm)
        _ = await show(activity("d", .waiting, 0.5))
        #expect(store.glance?.text == "1")
        store.seen()
        for id in ["a", "b", "d"] { _ = await store.answer(.end(id: id), of: farm) }
        _ = await show(activity(), of: script)
        #expect(store.glance?.text == "1" && store.glance?.note?.title == "script" && store.glance?.note?.state == "New")
    }

    @Test func whatIsOverIsToldUntilItIsSeen() async {
        _ = await show(activity("a", .failed))
        _ = await show(activity("b", .waiting))
        store.seen()
        #expect(store.glance?.urgency == .waiting)
        _ = await store.answer(.end(id: "b"), of: farm)
        #expect(store.glance == nil && store.entries.count == 1)
    }

    @Test func aNewProgramIsAskedAboutOnce() async throws {
        #expect(await show(activity(), of: script) == .asked)
        #expect(await show(activity("a", .working, 0.5), of: script) == .asked)
        #expect(store.entries.isEmpty && store.newcomers.count == 1 && ModuleContract.breaches(of: module) == [])
        #expect(store.glance?.urgency == .news)
        store.seen()
        #expect(store.glance == nil)
        store.decide(try #require(store.newcomers.first), isAllowed: true)
        #expect(store.entries.map(\.activity.progress) == [0.5] && store.newcomers.isEmpty)
        #expect(await show(activity(), of: script) == .shown)
    }

    @Test func aNoIsKept() async throws {
        _ = await show(activity(), of: script)
        store.decide(try #require(store.newcomers.first), isAllowed: false)
        #expect(store.entries.isEmpty && store.newcomers.isEmpty)
        for message in [.show(activity(), lifetime: .seconds(1)), .end(id: "a"), .awaitPress(id: "a")] as [ClientMessage] {
            #expect(await store.answer(message, of: script) == .refused(.notAllowed))
        }
    }

    @Test func theQuestionStaysAndWhatIsOverDoesNotComeBack() async throws {
        _ = await show(activity(), of: script, for: .seconds(5))
        clock.now += .seconds(6)
        store.decide(try #require(store.newcomers.first), isAllowed: true)
        #expect(store.entries.isEmpty)
        let other = Client.named("other")!
        _ = await show(activity(), of: other)
        #expect(await store.answer(.end(id: "a"), of: other) == .ended)
        store.decide(try #require(store.newcomers.first), isAllowed: true)
        #expect(store.entries.isEmpty)
    }

    @Test func onlySoManyAreAskedAboutAtOnce() async {
        for index in 0..<3 { #expect(await show(activity(), of: .named("n\(index)")!) == .asked) }
        #expect(await show(activity(), of: .named("n3")!) == .refused(.tooMany))
    }

    @Test func limitsAreTold() async {
        for index in 0..<3 { #expect(await show(activity("\(index)")) == .shown) }
        #expect(await show(activity("3")) == .refused(.tooMany))
        for _ in 0..<6 { _ = await store.answer(.end(id: "x"), of: farm) }
        #expect(await store.answer(.end(id: "x"), of: farm) == .refused(.tooOften))
    }

    @Test func theSettingsTakeItAway() async {
        _ = await show(activity())
        _ = await show(activity(), of: script)
        store.choicesChanged()
        #expect(store.entries.count == 1 && store.newcomers.count == 1)
        (choices.said[farm.id], choices.said[script.id]) = (false, true)
        store.choicesChanged()
        #expect(store.entries.isEmpty && store.newcomers.isEmpty)
    }

    @Test func itEndsByItself() async {
        let store = ActivityStore(door: ClosedDoor(), choices: choices) {}
        _ = await store.answer(.show(activity(), lifetime: .seconds(1)), of: farm)
        #expect(store.entries.count == 1)
        try? await Task.sleep(for: .milliseconds(1100))
        #expect(await eventually { store.entries.isEmpty })
    }

    @Test func aPressReachesWhoListens() async {
        _ = await show(activity())
        let listening = Task { await store.answer(.awaitPress(id: "a"), of: farm) }
        try? await Task.sleep(for: .milliseconds(30))
        store.press(stop, in: id())
        clock.now += .milliseconds(399)
        store.press(stop, in: id())
        clock.now += .milliseconds(1)
        store.press(activity().buttons[1], in: id())
        #expect(await listening.value == .pressed("more"), "what has only just come there takes no click")
    }

    @Test func aPressWaitsForTheProgram() async {
        _ = await show(activity())
        clock.now += .seconds(1)
        for _ in 0..<2 { store.press(stop, in: id()) }
        store.press(activity().buttons[1], in: id())
        store.press(Activity(id: "a", title: "a", buttons: [("other", "Other")])!.buttons[0], in: id())
        _ = await show(activity("a", .working, 0.5)) // goes on
        #expect(await store.answer(.awaitPress(id: "a"), of: farm) == .pressed("stop"))
        #expect(await store.answer(.awaitPress(id: "a"), of: farm) == .pressed("more"))
    }

    @Test func aFigureThatGoesOnKeepsTheButtonsAlive() async {
        _ = await show(activity("a", .working, 0.1))
        clock.now += .seconds(1)
        _ = await show(activity("a", .working, 0.2))
        store.press(stop, in: id())
        #expect(await store.answer(.awaitPress(id: "a"), of: farm) == .pressed("stop"))
        _ = await show(activity("a", .waiting, 0.2))
        store.press(stop, in: id()) // dead again
        let listening = Task { await store.answer(.awaitPress(id: "a"), of: farm) }
        try? await Task.sleep(for: .milliseconds(30))
        _ = await store.answer(.end(id: "a"), of: farm)
        #expect(await listening.value == .ended)
    }

    @Test func nobodyWaitsForWhatIsNotThere() async {
        #expect(await store.answer(.awaitPress(id: "a"), of: farm) == .ended)
        _ = await show(activity(), of: script)
        let first = Task { await store.answer(.awaitPress(id: "a"), of: script) }
        try? await Task.sleep(for: .milliseconds(30))
        let second = Task { await store.answer(.awaitPress(id: "a"), of: script) }
        #expect(await first.value == .ended, "another one listens in its place")
        second.cancel()
        #expect(await second.value == .ended)
        let third = Task { await store.answer(.awaitPress(id: "a"), of: script) }
        third.cancel()
        #expect(await third.value == .ended)
    }

    @Test func soManyPressesAreKept() async {
        let desk = PressDesk()
        for index in 0..<6 { desk.press("\(index)", in: id()) }
        for index in 0..<4 { #expect(await desk.next(in: id()) == .pressed("\(index)")) }
        desk.press("x", in: id())
        desk.keep { _ in false }
        let next = Task { await desk.next(in: id()) }
        next.cancel()
        #expect(await next.value == .ended)
    }

    @Test func eachStateHasThePlateThatItHasEverywhere() {
        let plates = Activity.State.allCases.map { ActivityLook(Activity(id: "a", title: "b", state: $0)!).plate }
        #expect(plates == [Plate.waiting, Plate.failure, Plate.working, Plate.done], "waiting, failed, working, finished")
    }

    @Test func aSymbolThatIsNotThereIsNotDrawn() {
        #expect(ActivityLook(Activity(id: "a", title: "b", symbol: "hammer")!).symbol == "hammer")
        #expect(ActivityLook(Activity(id: "a", title: "b", symbol: "no.such.symbol")!).symbol == "circle.dotted")
    }
}
