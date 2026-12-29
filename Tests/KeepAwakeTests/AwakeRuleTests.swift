@testable import KeepAwake
import Testing

struct AwakeRuleTests {
    private let start = ContinuousClock.now

    private func rule(onMains: Bool = true, _ charge: Int? = 80, work: Bool? = false) -> AwakeRule {
        var rule = AwakeRule()
        rule.take(PowerState(isOnMains: onMains, charge: charge))
        rule.take(work: work, at: start)
        return rule
    }

    @Test func offIsOffWhateverHappens() {
        for work in [true, false, nil] { #expect(rule(work: work).state(for: .off, at: start) == .free(nil)) }
        #expect(rule(onMains: false, 5).state(for: .off, at: start) == .free(nil), "nobody wanted anything, so nothing is paused")
    }

    @Test func alwaysAsksForNoWork() {
        for work in [true, false, nil] { #expect(rule(work: work).state(for: .always, at: start) == .held(.always)) }
    }

    @Test func nothingIsHeldBeforeThePowerIsKnown() {
        var rule = AwakeRule()
        rule.take(work: true, at: start)
        for choice in AwakeChoice.allCases { #expect(rule.state(for: choice, at: start) == .free(nil)) }
    }

    @Test func workHoldsAndNobodyWhoCouldTellDoesNot() {
        #expect(rule(work: true).state(for: .whileWorking, at: start) == .held(.work))
        #expect(rule(work: false).state(for: .whileWorking, at: start) == .free(.nothingWorks), "what was never at work leaves nothing behind")
        #expect(rule(work: nil).state(for: .whileWorking, at: start) == .free(.untold))
    }

    @Test func aMinuteAfterTheLastWorkItLetsGo() {
        var rule = rule(work: true)
        #expect(rule.end == nil)
        rule.take(work: false, at: start + .seconds(10))
        #expect(rule.end == start + .seconds(70))
        rule.take(work: false, at: start + .seconds(40)) // told again, it is no new end
        #expect(rule.end == start + .seconds(70))
        #expect(rule.state(for: .whileWorking, at: start + .seconds(69)) == .held(.work))
        #expect(rule.state(for: .whileWorking, at: start + .seconds(70)) == .free(.nothingWorks))
    }

    @Test func workThatGoesOnAgainHasNoEnd() {
        var rule = rule(work: true)
        rule.take(work: false, at: start)
        rule.take(work: true, at: start + .seconds(30))
        #expect(rule.end == nil && rule.state(for: .whileWorking, at: start + .seconds(500)) == .held(.work))
    }

    @Test func whoeverCouldTellIsGoneAndItLetsGoAtOnce() {
        var rule = rule(work: true)
        rule.take(work: false, at: start)
        rule.take(work: nil, at: start + .seconds(1))
        #expect(rule.end == nil && rule.state(for: .whileWorking, at: start + .seconds(1)) == .free(.untold))
        rule.take(work: false, at: start + .seconds(2))
        #expect(rule.state(for: .whileWorking, at: start + .seconds(2)) == .free(.nothingWorks))
    }

    /// Each step follows the one before it.
    @Test func aLowBatteryLetsGoAndTakesHoldAgainOnlyWellAbove() {
        var rule = rule(onMains: false, 24, work: true)
        for (charge, isLow) in [(24, false), (20, false), (19, true), (20, true), (25, true), (26, false), (25, false), (20, false), (19, true)] {
            rule.take(PowerState(isOnMains: false, charge: charge))
            #expect(rule.state(for: .always, at: start) == (isLow ? .free(.lowBattery) : .held(.always)), "\(charge)")
            #expect(rule.state(for: .whileWorking, at: start) == (isLow ? .free(.lowBattery) : .held(.work)), "\(charge)")
        }
        rule.take(PowerState(isOnMains: true, charge: 3))
        #expect(rule.state(for: .always, at: start) == .held(.always), "plugged in")
        rule.take(PowerState(isOnMains: false, charge: 21))
        #expect(rule.state(for: .always, at: start) == .held(.always), "unplugged above the limit")
    }

    @Test func aMacThatTellsNoChargeIsNeverLow() {
        #expect(rule(onMains: false, nil).state(for: .always, at: start) == .held(.always))
        #expect(rule(nil).state(for: .always, at: start) == .held(.always))
    }
}
