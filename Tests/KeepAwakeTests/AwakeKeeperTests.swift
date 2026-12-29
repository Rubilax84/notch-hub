@testable import KeepAwake
import Testing
import TestSupport

@MainActor @Suite(.timeLimit(.minutes(1)))
struct AwakeKeeperTests {
    @MainActor
    private final class Desk {
        let power: FakePower, work: FakeWork, blocker = FakeBlocker(), clock = TestClock()
        private(set) var saved: [AwakeChoice] = []
        let keeper: AwakeKeeper
        private var run: Task<Void, Never>?

        init(_ choice: AwakeChoice, power: PowerState? = PowerState(isOnMains: true, charge: 80), work: Bool? = false) {
            var save: (AwakeChoice) -> Void = { _ in }
            (self.power, self.work) = (FakePower(power), FakeWork(work))
            keeper = AwakeKeeper(choice, save: { save($0) }, power: self.power, work: self.work, blocker: blocker, clock: clock)
            save = { [unowned self] in saved.append($0) }
        }

        func start() { run = Task { [keeper] in await keeper.follow() } }

        func end() async {
            run?.cancel()
            await run?.value
        }

        func stands(_ state: AwakeState) async -> Bool { await eventually { keeper.state == state } }
    }

    private let always = "Notch Hub: Keep Mac Awake is set to Always", working = "Notch Hub: a printer prints"

    @Test func alwaysHoldsFromTheStartAndTheEndLetsGo() async {
        let desk = Desk(.always)
        #expect(desk.blocker.asked.isEmpty && desk.keeper.state == .free(nil), "not before it runs")
        desk.start()
        #expect(await desk.stands(.held(.always)))
        #expect(desk.blocker.standing == [always] && desk.saved.isEmpty)
        await desk.end()
        #expect(desk.blocker.standing.isEmpty && desk.keeper.state == .free(nil) && desk.keeper.choice == .always)
        desk.keeper.choice = .whileWorking
        desk.keeper.choice = .always
        #expect(desk.blocker.asked.count == 1, "whoever has ended takes nothing more")
        #expect(await eventually { desk.power.listening == 0 })
    }

    @Test func aChoiceIsSavedAndObeyedAtOnce() async {
        let desk = Desk(.off, work: true)
        desk.start()
        #expect(await eventually { desk.power.listening == 1 })
        desk.keeper.choice = .always
        #expect(await desk.stands(.held(.always)))
        desk.keeper.choice = .whileWorking
        #expect(await desk.stands(.held(.work)))
        #expect(desk.blocker.standing == [working] && !desk.blocker.hadGap, "the new one is there before the old one goes")
        desk.keeper.choice = .off
        #expect(desk.keeper.state == .free(nil) && desk.blocker.standing.isEmpty)
        #expect(desk.saved == [.always, .whileWorking, .off])
        await desk.end()
    }

    @Test func workHoldsAndAMinuteAfterItsEndIsOver() async {
        let desk = Desk(.whileWorking)
        desk.start()
        #expect(await desk.stands(.free(.nothingWorks)))
        #expect(desk.blocker.asked.isEmpty)
        desk.work.say(true)
        #expect(await desk.stands(.held(.work)))
        #expect(desk.blocker.standing == [working] && desk.clock.sleeping == 0, "no timer while it works")
        desk.work.say(false)
        #expect(await eventually { desk.clock.sleeping == 1 })
        desk.clock.advance(by: .seconds(59))
        try? await Task.sleep(for: .milliseconds(20))
        #expect(desk.keeper.state == .held(.work) && desk.clock.sleeping == 1)
        desk.clock.advance(by: .seconds(1))
        #expect(await desk.stands(.free(.nothingWorks)))
        #expect(desk.blocker.standing.isEmpty && desk.blocker.asked.count == 1 && desk.clock.sleeping == 0)
        #expect(desk.clock.tolerances.count == 1, "one wait and no more")
        desk.work.say(true)
        #expect(await desk.stands(.held(.work)))
        await desk.end()
    }

    @Test func betweenTwoTurnsNothingFlaps() async {
        let desk = Desk(.whileWorking, work: true)
        desk.start()
        #expect(await desk.stands(.held(.work)))
        desk.work.say(false)
        #expect(await eventually { desk.clock.sleeping == 1 })
        desk.clock.advance(by: .seconds(30))
        desk.work.say(true)
        #expect(await eventually { desk.clock.sleeping == 0 }, "the wait is called off")
        desk.clock.advance(by: .seconds(600))
        try? await Task.sleep(for: .milliseconds(20))
        #expect(desk.keeper.state == .held(.work) && desk.blocker.asked.count == 1 && !desk.blocker.hadGap)
        await desk.end()
    }

    @Test func aWaitIsForTheChoiceItBelongsToAndEndsWithTheKeeper() async {
        let desk = Desk(.whileWorking, work: true)
        desk.start()
        #expect(await desk.stands(.held(.work)))
        desk.work.say(false)
        #expect(await eventually { desk.clock.sleeping == 1 })
        desk.keeper.choice = .always
        try? await Task.sleep(for: .milliseconds(20))
        #expect(desk.clock.sleeping == 0, "it does not matter any more")
        desk.keeper.choice = .whileWorking
        #expect(await eventually { desk.clock.sleeping == 1 })
        #expect(desk.keeper.state == .held(.work), "the minute is not over yet")
        await desk.end()
        #expect(await eventually { desk.clock.sleeping == 0 })
        #expect(desk.blocker.standing.isEmpty)
    }

    @Test func aLowBatteryLetsGoAndPowerTakesHoldAgain() async {
        let desk = Desk(.always, power: PowerState(isOnMains: false, charge: 30))
        desk.start()
        #expect(await desk.stands(.held(.always)))
        desk.power.say(onMains: false, 19)
        #expect(await desk.stands(.free(.lowBattery)))
        #expect(desk.blocker.standing.isEmpty)
        desk.power.say(onMains: true, 19)
        #expect(await desk.stands(.held(.always)))
        #expect(desk.blocker.standing == [always])
        await desk.end()
    }

    @Test func nothingIsTakenBeforeThePowerIsKnown() async {
        let desk = Desk(.always, power: nil)
        desk.start()
        #expect(await eventually { desk.power.listening == 1 })
        try? await Task.sleep(for: .milliseconds(20))
        #expect(desk.keeper.state == .free(nil) && desk.blocker.asked.isEmpty)
        desk.power.say(onMains: false, 10)
        #expect(await desk.stands(.free(.lowBattery)))
        #expect(desk.blocker.asked.isEmpty)
        await desk.end()
    }

    @Test func whereNobodyCanTellItSaysSoAndHoldsNothing() async {
        let desk = Desk(.whileWorking, work: true)
        desk.start()
        #expect(await desk.stands(.held(.work)))
        desk.work.say(nil)
        #expect(await desk.stands(.free(.untold)))
        #expect(desk.blocker.standing.isEmpty && desk.clock.sleeping == 0)
        await desk.end()
    }

    @Test func aRefusalIsNoHoldAndIsTriedAgainWithTheNextNews() async {
        let desk = Desk(.always)
        desk.blocker.refuses = true
        desk.start()
        #expect(await desk.stands(.free(.refused)))
        #expect(!desk.keeper.state.isHeld)
        desk.blocker.refuses = false
        desk.power.say(onMains: false, 70)
        #expect(await desk.stands(.held(.always)))
        await desk.end()
    }
}
