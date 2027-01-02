import CryptoKit
import Foundation
import PhoneWords
import Presence
@testable import Reaching
import Testing

extension Watch.Step {
    static func send(_ fact: PhoneFact, more: Int) -> Self { .send(PhoneMessage(fact, and: Array(repeating: PhoneFact(.claude, .waits(nil)), count: more))) }
}

/// When something is told on the phone: .lead/phone has the table, docs/phone.md says it.
struct WatchTests {
    private static let start = SuspendingClock.now

    /// A Mac with a person who comes and goes, and time in the hand of the test.
    private struct Bench {
        var watch = Watch()
        var now = start
        var isLocked = false
        /// When there was input last.
        var touched = start
        var wanted: (PhoneFact) -> Bool = { _ in true }
        var asked = 0
        private var all: [Notice] = []

        var absence: Absence { Absence(isLocked: isLocked, idle: now - touched) }

        /// Something has happened before, so that what comes is new only where it is said to be.
        /// Session "a" has been told of twice just now where it is to be `tired`: with the next one it rests.
        init(isTired: Bool = false) {
            var told = Told()
            if isTired { for _ in 1..<Told.atOnce { told.tell(waitOf: "a", asking: nil, began: nil, at: now) } }
            watch = Watch(told: told)
            watch.hear(new: [], all: [], at: now) { false }
        }

        mutating func tell(_ all: Notice..., new: [Notice]? = nil) {
            let absence = absence
            watch.hear(new: new ?? all.filter { !self.all.contains($0) && !$0.isCard }, all: all, at: now) { Watch.isAway(absence) }
            self.all = all
        }

        mutating func pass(_ seconds: Double) { now += .milliseconds(Int(seconds * 1000)) }
        mutating func lock() {
            isLocked = true
            watch.lock(at: now) { [now, touched] in now - touched }
        }

        mutating func next() -> Watch.Step? {
            var asked = 0
            defer { self.asked += asked }
            let absence = absence
            return watch.next(at: now, { asked += 1; return absence }, isWanted: wanted)
        }

        func at(_ seconds: Double) -> Watch.Step { .wait(until: start + .milliseconds(Int(seconds * 1000))) }
    }

    private static let shop = PhoneFact(.claude, .waits(nil), in: "/work/shop"), command = PhoneFact(.claude, .waits(.command), in: "/work/shop"), edit = PhoneFact(.claude, .waits(.edit), in: "/work/shop")
    private static let stop = PhoneFact(.claude, .failed(.limit), in: "/work/shop"), codex = PhoneFact(.codex, .waits(.question))
    private static let waits = Notice(about: "a", shop, began: 1000), card = Notice(about: "a", command, isCard: true), failed = Notice(about: "a", stop, began: 1000), other = Notice(about: "b", codex)

    /// The same session, and another time that it stands so.
    private static func again(_ notice: Notice, after seconds: Double = 60) -> Notice { Notice(about: notice.about, notice.fact, began: 1000 + seconds) }

    // MARK: Who waits

    @Test func awayItIsToldOnceAfterHalfAMinute() {
        var bench = Bench()
        bench.isLocked = true
        bench.tell(Self.waits)
        #expect(bench.next() == bench.at(30))
        bench.pass(29.999)
        #expect(bench.next() == bench.at(30) && bench.asked == 0, "nobody is asked before it is due")
        bench.pass(0.001)
        #expect(bench.next() == .send(Self.shop, more: 0))
        #expect(bench.next() == nil)
        bench.pass(3600)
        bench.tell(Self.waits)
        bench.lock()
        bench.pass(3600)
        #expect(bench.next() == nil, "the same one goes on waiting")
    }

    @Test func answeredASecondBeforeNothingIsTold() {
        var bench = Bench()
        bench.isLocked = true
        bench.tell(Self.waits)
        bench.pass(29)
        bench.tell()
        #expect(bench.next() == nil)
        bench.pass(60)
        #expect(bench.next() == nil && bench.asked == 0)
    }

    @Test func whoIsThereIsLookedAtAgainWhenFiveMinutesCouldBeFull() {
        var bench = Bench()
        bench.pass(10)
        bench.tell(Self.waits)
        bench.pass(30)
        #expect(bench.next() == bench.at(300), "the last input was 40 s ago")
        bench.pass(100)
        bench.touched = bench.now // a key at 140
        #expect(bench.next() == bench.at(300) && bench.asked == 1)
        bench.pass(160)
        #expect(bench.next() == bench.at(440) && bench.asked == 2)
        bench.pass(139.999)
        #expect(bench.next() == bench.at(440))
        bench.pass(0.001)
        #expect(bench.next() == .send(Self.shop, more: 0), "the half minute is long over")
    }

    @Test func whoHasBeenAwayForLongIsToldAfterHalfAMinuteToo() {
        var bench = Bench()
        bench.pass(1000)
        bench.tell(Self.waits)
        #expect(bench.next() == bench.at(1030))
        bench.pass(30)
        #expect(bench.next() == .send(Self.shop, more: 0))
    }

    @Test func whoComesBackJustBeforeIsNotTold() {
        var bench = Bench()
        bench.isLocked = true
        bench.pass(1000)
        bench.tell(Self.waits)
        bench.pass(29.9)
        (bench.isLocked, bench.touched) = (false, bench.now)
        bench.pass(0.1)
        #expect(bench.next() == bench.at(1029.9 + 300))
    }

    @Test func lockedLaterItIsToldHalfAMinuteAfterThat() {
        var bench = Bench()
        bench.tell(Self.waits)
        bench.pass(100)
        bench.touched = bench.now
        #expect(bench.next() == bench.at(400))
        bench.lock()
        #expect(bench.next() == bench.at(130))
        bench.pass(30)
        #expect(bench.next() == .send(Self.shop, more: 0))
    }

    @Test func lockedForAMomentNothingIsTold() {
        var bench = Bench()
        bench.tell(Self.waits)
        bench.pass(20)
        bench.lock()
        bench.pass(10)
        #expect(bench.next() == bench.at(50), "the later of the two counts")
        (bench.isLocked, bench.touched) = (false, bench.now)
        bench.pass(20)
        #expect(bench.next() == bench.at(330))
    }

    // MARK: One or another

    /// Also where nobody has seen it gone in between, and where the hub does not call it new.
    @Test(arguments: [true, false], [true, false]) func anotherWaitIsToldAgain(wasSeenGone: Bool, isNew: Bool) {
        var bench = Bench()
        bench.isLocked = true
        bench.tell(Self.waits)
        bench.pass(30)
        #expect(bench.next() == .send(Self.shop, more: 0))
        bench.watch.sent(at: bench.now)
        bench.pass(600)
        if wasSeenGone { bench.tell() }
        bench.tell(Self.again(Self.waits), new: isNew ? [Self.again(Self.waits)] : [])
        #expect(bench.next() == bench.at(660))
        bench.pass(30)
        #expect(bench.next() == .send(Self.shop, more: 0))
    }

    // MARK: How often

    /// Three at once, for they may be answered from afar. Then ever more seldom, until it was calm for longer than the last rest.
    @Test(arguments: [(2, 1799, false), (2, 1800, true), (3, 1799, false), (3, 1800, true), (4, 2399, false), (4, 2400, true), (6, 2999, false), (6, 3000, true)] as [(Int, Double, Bool)])
    func aSessionThatNeverStopsIsToldOfEverMoreSeldom(calm: (after: Int, lasts: Double, isCalm: Bool)) {
        var bench = Bench(), count = 0.0
        bench.isLocked = true
        /// How long after its beginning the next wait is told of.
        func delay() -> Double {
            count += 1
            bench.tell(Self.again(Self.waits, after: 100 * count))
            var delay = 0.0, step = bench.next()
            while case .wait(let moment)? = step, moment > bench.now { // half a minute, and then what is left of the rest
                delay += (moment - bench.now) / .seconds(1)
                bench.now = moment
                step = bench.next()
            }
            #expect(step == .send(Self.shop, more: 0))
            bench.watch.sent(at: bench.now)
            bench.tell()
            return delay
        }
        let delays: [Double] = [30, 30, 30, 600, 1200, 1800, 1800, 1800]
        #expect((0..<calm.after).map { _ in delay() } == Array(delays.prefix(calm.after)))
        bench.pass(calm.lasts - 30)
        #expect(delay() == 30)
        #expect(delay() == (calm.isCalm ? 30 : delays[calm.after + 1]))
    }

    /// What the relay takes of one Mac in a day is 60: one session that waits again every minute leaves room for the others.
    @Test func aDayOfOneRestlessSessionLeavesRoomForTheOthers() {
        var bench = Bench(), sent = 0, minute = 0.0
        bench.isLocked = true
        while minute < 24 * 60 {
            minute += 1
            bench.tell(Self.again(Self.waits, after: 60 * minute))
            bench.pass(40)
            if case .send? = bench.next() { sent += 1; bench.watch.sent(at: bench.now) }
            bench.tell()
            bench.pass(20)
        }
        #expect((3...55).contains(sent), "\(sent)")
    }

    @Test(arguments: Visit.allCases) func somebodyAtTheMacEndsTheRest(visit: Visit) {
        var bench = Bench(isTired: true)
        bench.pass(1000)
        bench.isLocked = visit != .lockedByItself
        bench.tell(Self.waits)
        bench.pass(30)
        #expect(bench.next() == .send(Self.shop, more: 0))
        bench.watch.sent(at: bench.now)
        bench.pass(100)
        make(visit, &bench)
        let isSameTold = bench.watch.told.hasWait(of: "a", began: 1000)
        #expect(isSameTold, "the same wait is still known")
        // The screen that stayed open is heard of when something is due.
        if visit == .stillOpen {
            bench.tell(Self.other)
            bench.pass(30)
            _ = bench.next()
            bench.isLocked = true
        }
        let now = bench.now
        bench.tell(Self.again(Self.waits))
        bench.pass(30)
        #expect(bench.next() == (visit.counts ? .send(Self.shop, more: 0) : .wait(until: now - .seconds(visit == .lockedAgain ? 105 : 100) + .seconds(600))))
    }

    /// Half a minute after it began, or ten minutes after the last one was told of, whichever is later.
    @Test(arguments: [(60, 630), (599, 630), (601, 631)] as [(Double, Double)], [true, false]) func theFirstRestIsTenMinutes(moments: (Double, Double), hasTime: Bool) {
        let (begins, told) = moments
        var bench = Bench(isTired: true)
        bench.isLocked = true
        let first = hasTime ? Self.waits : Notice(about: "a", Self.shop), second = hasTime ? Self.again(Self.waits) : first
        bench.tell(first)
        bench.pass(30)
        #expect(bench.next() == .send(Self.shop, more: 0))
        bench.watch.sent(at: bench.now)
        bench.tell()
        bench.pass(begins - 30)
        bench.tell(second)
        #expect(bench.next() == bench.at(begins + 30))
        bench.pass(30)
        if told > begins + 30 { #expect(bench.next() == bench.at(told)) }
        bench.now = Self.start + .milliseconds(Int(told * 1000) - 1)
        #expect(bench.next() == bench.at(told))
        bench.pass(0.001)
        #expect(bench.next() == .send(Self.shop, more: 0))
    }

    /// Somebody was at the open screen during the rest, and nothing else was due that would have told of it.
    @Test(arguments: [true, false]) func aVisitWithoutALockEndsTheRest(isBeforeTheWait: Bool) {
        var bench = Bench(isTired: true)
        bench.isLocked = true
        bench.tell(Self.waits)
        bench.pass(30)
        #expect(bench.next() == .send(Self.shop, more: 0))
        bench.watch.sent(at: bench.now)
        bench.pass(30)
        if !isBeforeTheWait { bench.tell(Self.again(Self.waits)) }
        bench.pass(20)
        (bench.isLocked, bench.touched) = (false, bench.now) // at 80 s
        bench.pass(1)
        if isBeforeTheWait { bench.tell(Self.again(Self.waits)) }
        bench.pass(30)
        #expect(bench.next() == bench.at(380), "they may go")
        bench.pass(269)
        #expect(bench.next() == .send(Self.shop, more: 0))
    }

    @Test func nobodyElseIsHeldBackAndALockBringsNothingForward() {
        var bench = Bench(isTired: true)
        bench.isLocked = true
        bench.tell(Self.waits)
        bench.pass(30)
        #expect(bench.next() == .send(Self.shop, more: 0))
        bench.watch.sent(at: bench.now)
        bench.pass(30)
        bench.tell(Self.again(Self.waits), Self.other)
        bench.pass(30)
        #expect(bench.next() == .send(Self.codex, more: 0))
        bench.watch.sent(at: bench.now)
        #expect(bench.next() == bench.at(630))
        bench.lock()
        #expect(bench.next() == bench.at(630))
        bench.pass(525)
        bench.lock()
        #expect(bench.next() == bench.at(645), "half a minute from the lock is later")
    }

    /// Answered meanwhile, or the user is back: what was held back is told only if it is still so.
    @Test(arguments: [true, false]) func whatWasHeldBackIsLookedAtOnceMore(isAnswered: Bool) {
        var bench = Bench(isTired: true)
        bench.isLocked = true
        bench.tell(Self.waits)
        bench.pass(30)
        #expect(bench.next() == .send(Self.shop, more: 0))
        bench.watch.sent(at: bench.now)
        bench.tell(Self.again(Self.waits))
        bench.pass(300)
        if isAnswered { bench.tell() }
        bench.pass(300)
        (bench.isLocked, bench.touched) = (false, bench.now)
        #expect(bench.next() == (isAnswered ? nil : bench.at(930)))
    }

    /// The connection to a server was lost, and its clock is read anew. The hub may call it new: it forgets after a while, and knows no such clock.
    @Test(arguments: [0, 0.3, 9.9, -9.9, 10] as [Double], [true, false]) func theSameWaitIsNotToldAgain(wobble: Double, wasGone: Bool) {
        var bench = Bench(), same = Self.again(Self.waits, after: wobble)
        bench.isLocked = true
        bench.tell(Self.waits)
        bench.pass(30)
        #expect(bench.next() == .send(Self.shop, more: 0))
        if wasGone { bench.tell() }
        bench.pass(1000)
        bench.tell(same, new: [same])
        bench.pass(30)
        #expect(bench.next() == (wobble < 10 ? nil : .send(Self.shop, more: 0)))
        // So for what had gone wrong while the user was there.
        (bench, same) = (Bench(), Self.again(Self.failed, after: wobble))
        bench.tell(Self.failed)
        bench.pass(30)
        bench.lock()
        bench.tell(same, new: [same])
        bench.pass(30)
        #expect(bench.next() == (wobble < 10 ? nil : .send(Self.stop, more: 0)))
    }

    /// The user was there, the connection to the server was lost for a moment, and then they went.
    @Test func whoWasNotToldOfYetIsNotLostWithAConnection() {
        var bench = Bench()
        bench.tell(Self.waits)
        bench.pass(10)
        bench.tell()
        #expect(bench.next() == nil)
        bench.pass(10)
        bench.tell(Self.waits, new: [])
        #expect(bench.next() == bench.at(50), "half a minute from when it is seen again")
        bench.lock()
        bench.pass(30)
        #expect(bench.next() == .send(Self.shop, more: 0))
    }

    @Test(arguments: [true, false]) func afterANewStartOnlyWhoWasNotToldOfIsTold(wasTold: Bool) {
        var bench = Bench()
        bench.tell(Self.waits, Self.failed)
        if wasTold { bench.lock() }
        bench.pass(30)
        #expect(bench.next() == (wasTold ? .send(Self.shop, more: 0) : bench.at(300)))
        let told = bench.watch.told
        #expect(told.isEmpty != wasTold)
        for _ in 0..<3 {
            bench.watch = Watch(told: told)
            bench.lock()
            bench.tell(new: [])
            bench.tell(Self.waits, Self.failed, new: [])
            bench.pass(30)
            #expect(bench.next() == (wasTold ? nil : .send(Self.shop, more: 0)), "what had gone wrong the user may have seen")
        }
    }

    /// One session is open in two places, and waits in both.
    @Test func twoPlacesOfOneSessionAreOneWaitAndDoNotHoldEachOtherBack() {
        var bench = Bench()
        bench.isLocked = true
        let two = Self.again(Self.waits)
        bench.tell(two, Self.waits)
        bench.pass(20)
        bench.tell(Self.waits, two, Self.other, new: []) // whichever stands first
        #expect(bench.next() == bench.at(30))
        bench.pass(10)
        #expect(bench.next() == .send(Self.shop, more: 0))
        bench.tell(two, Self.waits, new: [])
        bench.pass(30)
        #expect(bench.next() == nil)
    }

    /// The card was told of before the list had a word of the session.
    @Test func aWaitThatItsCardHasToldIsNotToldByTheList() {
        var bench = Bench()
        bench.isLocked = true
        bench.tell(Self.card)
        bench.pass(30)
        #expect(bench.next() == .send(Self.command, more: 0) && !bench.watch.told.hasWait(of: "a", began: 1000))
        bench.tell(Self.card, Self.waits)
        bench.tell()
        bench.tell(Self.waits, new: [])
        bench.pass(30)
        #expect(bench.next() == nil && bench.watch.told.hasWait(of: "a", began: 1000))
    }

    /// The same session asks again: its card is there a moment before the list tells of it.
    @Test func aCardOfAnotherWaitIsToldToo() {
        var bench = Bench(isTired: true)
        bench.isLocked = true
        bench.tell(Self.waits)
        bench.pass(30)
        #expect(bench.next() == .send(Self.shop, more: 0))
        bench.watch.sent(at: bench.now)
        bench.tell(Self.card, Self.waits, new: [])
        #expect(bench.next() == nil)
        bench.tell(Self.card, Self.again(Self.waits), new: [])
        #expect(bench.next() == bench.at(60))
        bench.pass(30)
        #expect(bench.next() == bench.at(630))
        bench.pass(570)
        #expect(bench.next() == .send(Self.command, more: 0))
    }

    @Test func aCardAndTheListAreOneWhicheverIsFirst() {
        for isCardFirst in [true, false] {
            var bench = Bench()
            bench.isLocked = true
            if isCardFirst { bench.tell(Self.card) } else { bench.tell(Self.waits) }
            bench.pass(5)
            bench.tell(Self.card, Self.waits)
            #expect(bench.next() == bench.at(30), "it began with the first")
            bench.pass(25)
            #expect(bench.next() == .send(Self.command, more: 0))
            bench.pass(40)
            bench.tell(Self.waits)
            #expect(bench.next() == nil, "the card is over, and it still waits")
        }
    }

    @Test func whatACardSaidStaysTrueWhileTheAgentWaits() {
        var bench = Bench()
        bench.tell(Self.card, Self.waits)
        bench.pass(60)
        bench.tell(Self.waits)
        bench.pass(240)
        #expect(bench.next() == .send(Self.command, more: 0))
        bench = Bench()
        bench.isLocked = true
        bench.tell(Self.card, Self.waits)
        bench.tell(Notice(about: "a", Self.edit, isCard: true), Self.waits)
        bench.pass(30)
        #expect(bench.next() == .send(Self.edit, more: 0), "another card says what it waits with now")
        bench = Bench()
        bench.isLocked = true
        bench.tell(Self.card, Self.waits)
        bench.tell(Self.again(Self.waits), new: [])
        bench.pass(30)
        #expect(bench.next() == .send(Self.shop, more: 0), "of another wait the old card says nothing")
    }

    private static func titled(_ notice: Notice, _ title: String?) -> Notice {
        Notice(about: notice.about, notice.fact.titled(asIn: [PhoneFact(.claude, .waits(nil), titled: title)]), began: notice.began, isCard: notice.isCard)
    }

    /// An agent gives its session a name, and another one, when it likes.
    @Test func whoWaitsIsToldUnderTheNewestNameAndOnce() {
        var bench = Bench()
        bench.isLocked = true
        bench.tell(Self.titled(Self.waits, nil))
        bench.pass(10)
        bench.tell(Self.titled(Self.waits, "Shop"))
        bench.pass(10)
        bench.tell(Self.titled(Self.waits, "Checkout tests"))
        #expect(bench.next() == bench.at(30), "it waits no longer for that")
        bench.pass(10)
        #expect(bench.next() == .send(Self.titled(Self.waits, "Checkout tests").fact, more: 0))
        bench.pass(3600)
        bench.tell(Self.titled(Self.waits, "Refunds"))
        #expect(bench.next() == nil)
        bench.pass(3600)
        #expect(bench.next() == nil, "under another name it is the same wait")
    }

    @Test func whatTheCardSaidStaysAndTheNameIsTheNewest() {
        var bench = Bench()
        bench.isLocked = true
        bench.tell(Self.titled(Self.card, "Shop"), Self.titled(Self.waits, "Shop"))
        bench.tell(Self.titled(Self.waits, "Checkout tests"))
        bench.tell(Self.titled(Self.waits, nil))
        bench.pass(30)
        #expect(bench.next() == .send(Self.titled(Self.card, "Checkout tests").fact, more: 0), "a name that is not told for a moment is not lost")
        bench = Bench()
        bench.isLocked = true
        bench.tell(Self.titled(Self.waits, "Shop"))
        bench.tell(Self.titled(Self.card, nil))
        bench.pass(30)
        #expect(bench.next() == .send(Self.titled(Self.card, "Shop").fact, more: 0), "nor by a card whose session has gone from the list")
    }

    @Test func whatHasGoneWrongIsToldUnderTheNewestNameAndOnce() {
        var bench = Bench()
        bench.isLocked = true
        bench.tell(Self.titled(Self.failed, "Shop"))
        bench.tell(Self.titled(Self.failed, "Checkout tests"), new: [])
        bench.pass(30)
        #expect(bench.next() == .send(Self.titled(Self.failed, "Checkout tests").fact, more: 0))
        bench.tell(Self.titled(Self.failed, "Refunds"))
        bench.pass(60)
        #expect(bench.next() == nil)
    }

    /// Where nobody tells since when it waits, nobody can say whether it was told of in the last run.
    @Test(arguments: [true, false]) func withoutATimeItHasToBeNew(isNew: Bool) {
        var bench = Bench()
        bench.isLocked = true
        let waits = Notice(about: "a", Self.shop)
        bench.tell(waits, new: isNew ? [waits] : [])
        #expect(bench.next() == (isNew ? bench.at(30) : nil))
        bench.pass(30)
        #expect(bench.next() == (isNew ? .send(Self.shop, more: 0) : nil))
        bench.tell(waits, new: [])
        #expect(bench.next() == nil)
        bench.tell(Self.card, waits, new: [])
        #expect(bench.next() == (isNew ? nil : bench.at(60)), "a card is a request of now")
    }

    @Test func whoWaitsWhenOneBeginsToListenIsToldOf() {
        for absence in [Absence(isLocked: false, idle: .zero), Absence(isLocked: true, idle: .zero)] {
            var watch = Watch()
            watch.hear(new: [], all: [Self.waits, Self.failed], at: Self.start) { Watch.isAway(absence) }
            #expect(watch.next(at: Self.start + .seconds(30), { Absence(isLocked: true, idle: .zero) }, isWanted: { _ in true }) == .send(Self.shop, more: 0), "what had gone wrong is from before")
        }
    }

    // MARK: What has gone wrong

    @Test(arguments: [true, false]) func aFailureIsToldOnlyToWhoWasAwayWhenItCame(isAway: Bool) {
        var bench = Bench()
        bench.isLocked = isAway
        bench.tell(Self.failed)
        #expect(bench.next() == (isAway ? bench.at(30) : nil))
        bench.pass(10)
        bench.lock()
        bench.pass(20)
        #expect(bench.next() == (isAway ? .send(Self.stop, more: 0) : nil), "a lock changes nothing of it")
        bench.pass(3600)
        bench.tell(Self.failed)
        #expect(bench.next() == nil)
    }

    @Test func aFailureThatIsOverOrSeenIsNotTold() {
        var bench = Bench()
        bench.isLocked = true
        bench.tell(Self.failed)
        bench.pass(29)
        bench.tell()
        bench.pass(1)
        #expect(bench.next() == nil)
        bench.tell(Self.failed)
        bench.pass(30)
        (bench.isLocked, bench.touched) = (false, bench.now)
        #expect(bench.next() == nil, "the user is back and sees it in the notch")
        bench.lock()
        bench.pass(600)
        #expect(bench.next() == nil)
    }

    private static let bill = PhoneFact(.claude, .failed(.billing), in: "/work/shop")
    private static func failed(_ fact: PhoneFact = stop, at moment: Double) -> Notice { Notice(about: "a", fact, began: moment) }

    /// As a loop does that has reached its limit.
    @Test func whatStopsAgainForTheSameReasonIsToldOnce() {
        var bench = Bench()
        bench.isLocked = true
        bench.tell(Self.failed)
        bench.pass(30)
        #expect(bench.next() == .send(Self.stop, more: 0))
        bench.watch.sent(at: bench.now)
        for round in 1...3 {
            bench.pass(600)
            bench.tell(Self.failed(at: 1000 + Double(round) * 600))
            bench.pass(30)
            #expect(bench.next() == nil)
        }
        bench.pass(600)
        bench.tell(Self.failed(Self.bill, at: 9000))
        bench.pass(30)
        #expect(bench.next() == .send(Self.bill, more: 0), "another reason is told")
        bench.watch.sent(at: bench.now)
        bench.pass(600)
        bench.tell(Self.failed(at: 10_000), Self.other, Notice(about: "b", Self.stop, began: 10_000))
        bench.pass(30)
        #expect(bench.next() == .send(Self.codex, more: 1), "the first one is still known, and is not counted among those that are told")
        #expect(bench.next() == nil)
    }

    @Test func aStopIsNotTakenForAWaitThatWasTold() {
        var bench = Bench()
        bench.isLocked = true
        bench.tell(Self.waits)
        bench.pass(30)
        #expect(bench.next() == .send(Self.shop, more: 0))
        bench.watch.sent(at: bench.now)
        bench.tell(Self.failed)
        bench.pass(30)
        #expect(bench.next() == .send(Self.stop, more: 0), "nor does it rest")
    }

    enum Visit: CaseIterable {
        case nobody, mouseOnALockedScreen, lockedByItself
        case stillOpen, lockedAgain

        var counts: Bool { self == .stillOpen || self == .lockedAgain }
    }

    private func make(_ visit: Visit, _ bench: inout Bench) {
        switch visit {
        case .nobody: break
        case .mouseOnALockedScreen: bench.touched = bench.now
        case .lockedByItself: bench.lock()
        case .stillOpen: (bench.isLocked, bench.touched) = (false, bench.now)
        case .lockedAgain:
            (bench.isLocked, bench.touched) = (false, bench.now)
            bench.pass(5)
            bench.lock()
        }
    }

    @Test(arguments: Visit.allCases) func somebodyAtTheMacMakesItNewsAgain(visit: Visit) {
        var bench = Bench()
        bench.pass(1000)
        bench.isLocked = visit != .lockedByItself
        bench.tell(Self.failed)
        bench.pass(30)
        #expect(bench.next() == .send(Self.stop, more: 0))
        bench.watch.sent(at: bench.now)
        bench.pass(100)
        make(visit, &bench)
        bench.pass(1000)
        bench.tell(Self.failed(at: 5000))
        bench.pass(30)
        #expect(bench.next() == (visit.counts ? .send(Self.stop, more: 0) : nil))
    }

    /// The clock of a Mac that was started anew is behind what was told.
    @Test(arguments: [true, false]) func afterANewStartWhatWasToldIsKnown(isOfTheMac: Bool) {
        var bench = Bench(isTired: true)
        bench.isLocked = true
        bench.tell(Self.waits, Self.failed)
        bench.pass(30)
        #expect(bench.next() == .send(Self.shop, more: 1))
        let told = bench.watch.told
        #expect(told == (try? JSONDecoder().decode(Told.self, from: JSONEncoder().encode(told))) && !told.isEmpty)
        let now = isOfTheMac ? Self.start - .seconds(1000) : bench.now
        func step(_ all: Notice..., after seconds: Double) -> Watch.Step? {
            var watch = Watch(told: told.afterAStart(at: now))
            watch.hear(new: all, all: all, at: now) { true }
            return watch.next(at: now + .seconds(seconds), { Absence(isLocked: true, idle: .seconds(5000)) }, isWanted: { _ in true })
        }
        #expect(step(Self.waits, after: 30) == nil)
        #expect(step(Self.again(Self.waits), after: 30) == (isOfTheMac ? .send(Self.shop, more: 0) : .wait(until: now + .seconds(600))))
        #expect(step(Self.failed(at: 2000), after: 30) == (isOfTheMac ? .send(Self.stop, more: 0) : nil), "somebody has signed in")
        var rested = told.afterAStart(at: now)
        rested.tell(waitOf: "a", asking: nil, began: 9000, at: now)
        #expect((rested.restEnds(of: "a", asking: nil) == nil) == isOfTheMac)
    }

    @Test func onlyTheLastTwoHundredAreKept() {
        var told = Told()
        for place in 0..<201 {
            told.tell(waitOf: "\(place)", asking: nil, began: 1000, at: Self.start + .seconds(place))
            told.tell(failureOf: "\(place)", nil, at: Self.start + .seconds(place))
        }
        #expect(!told.hasWait(of: "0", began: 1000) && told.hasWait(of: "1", began: 1000) && told.hasWait(of: "200", began: 1000))
        #expect(!told.hasFailure(of: "0", nil) && told.hasFailure(of: "1", nil) && told.hasFailure(of: "200", nil) && !told.hasFailure(of: "200", .limit))
        told.tell(waitOf: "200", asking: nil, began: 9000, at: Self.start + .seconds(900))
        #expect(told.hasWait(of: "1", began: 1000) && !told.hasWait(of: "200", began: 1000) && told.hasWait(of: "200", began: 9000))
    }

    /// The word of why may come a moment after the list.
    @Test func whyItHasStoppedIsWhatIsKnownThen() {
        var bench = Bench()
        bench.isLocked = true
        bench.tell(Notice(about: "a", PhoneFact(.claude, .failed(nil))))
        bench.tell(Self.failed, new: [])
        bench.pass(30)
        #expect(bench.next() == .send(Self.stop, more: 0))
    }

    // MARK: A start, builds and reviews

    private static let start1 = Notice(about: "start", .start(of: .claude, in: "/work/shop"), isCard: true)
    private static let build = Notice(about: "build", .build(in: "acme/shop")), build2 = Notice(about: "build 2", .build(in: "acme/moon")), review = Notice(about: "review", .review(in: "acme/shop"), began: 1000)

    /// Away, and told of a build just now, at 30 s.
    private static func afterABuild() -> Bench {
        var bench = Bench()
        bench.isLocked = true
        bench.tell(build)
        bench.pass(30)
        #expect(bench.next() == .send(PhoneMessage(build.fact)))
        bench.watch.sent(at: bench.now)
        return bench
    }

    @Test func aStoppedStartIsWaitedForLikeAnAgent() {
        var bench = Bench()
        bench.pass(10)
        bench.tell(Self.start1)
        bench.pass(30)
        #expect(bench.next() == bench.at(300), "the user is there, and may go")
        bench.lock()
        bench.pass(30)
        #expect(bench.next() == .send(PhoneMessage(Self.start1.fact)))
        bench.pass(3600)
        bench.tell(Self.start1)
        #expect(bench.next() == nil)
    }

    @Test(arguments: [build, review], [true, false]) func buildsAndReviewsAreToldOnlyToWhoWasAway(notice: Notice, isAway: Bool) {
        var bench = Bench()
        bench.isLocked = isAway
        bench.tell(notice)
        #expect(bench.next() == (isAway ? bench.at(30) : nil))
        bench.pass(10)
        bench.lock()
        bench.pass(20)
        #expect(bench.next() == (isAway ? .send(PhoneMessage(notice.fact)) : nil))
        bench = Bench()
        bench.isLocked = true
        bench.tell(notice, new: [])
        #expect(bench.next() == nil, "it was there before")
    }

    @Test func whoWasThereMeanwhileHasSeenABuild() {
        var bench = Bench()
        bench.pass(400)
        bench.tell(Self.build)
        bench.pass(10)
        bench.touched = bench.now
        bench.pass(5)
        bench.lock()
        bench.pass(600)
        #expect(bench.next() == nil)
    }

    @Test func whatMattersMostIsToldFirst() {
        let all = [Self.start1, Self.failed, Self.build, Self.review], waits = Notice(about: "w", Self.shop, began: 1000)
        for count in 0..<all.count {
            var bench = Bench()
            bench.isLocked = true
            let left = Array(all.dropFirst(count)), told = [left.reversed(), [waits]].flatMap { $0 }
            bench.watch.hear(new: told, all: told, at: bench.now) { true }
            bench.pass(30)
            #expect(bench.next() == .send(PhoneMessage(Self.shop, and: left.map(\.fact))))
            bench = Bench()
            bench.isLocked = true
            bench.watch.hear(new: left.reversed(), all: left.reversed(), at: bench.now) { true }
            bench.pass(30)
            #expect(bench.next() == .send(PhoneMessage(left[0].fact, and: left.dropFirst().map(\.fact))))
        }
    }

    @Test func ofBuildsAndReviewsThereIsOneMessageAnHour() {
        var bench = Self.afterABuild()
        bench.pass(600)
        bench.tell(Self.build, Self.build2, Self.waits, Self.start1)
        bench.pass(30)
        #expect(bench.next() == .send(PhoneMessage(Self.shop, and: [Self.start1.fact])), "no agent is held back, and none takes a build along")
        bench.watch.sent(at: bench.now)
        #expect(bench.next() == bench.at(3630))
        bench.pass(1000)
        bench.tell(Self.build, Self.build2, Self.review, Self.waits, Self.start1)
        bench.pass(1969.999)
        #expect(bench.next() == bench.at(3630))
        bench.pass(0.001)
        #expect(bench.next() == .send(PhoneMessage(Self.build2.fact, and: [Self.review.fact])))
        #expect(bench.next() == nil)
    }

    @Test func whatIsOverWithinTheHourIsNotTold() {
        var bench = Self.afterABuild()
        bench.tell(Self.build, Self.build2)
        bench.pass(1000)
        #expect(bench.next() == bench.at(3630))
        bench.tell(Self.build)
        bench.pass(3000)
        #expect(bench.next() == nil)
    }

    /// With a lock at the end of it or not.
    @Test(arguments: [true, false]) func somebodyAtTheMacEndsTheHourAndHasSeenWhatWasKept(locks: Bool) {
        var bench = Self.afterABuild()
        bench.tell(Self.build, Self.build2)
        bench.pass(1000)
        #expect(bench.next() == bench.at(3630))
        (bench.isLocked, bench.touched) = (false, bench.now)
        bench.pass(400)
        if locks { bench.lock() }
        bench.tell(Self.build, Self.build2, Self.review)
        bench.pass(30)
        #expect(bench.next() == .send(PhoneMessage(Self.review.fact)), "the hour is over, and the other one was there to be seen")
        bench.watch.sent(at: bench.now)
        bench.pass(3600)
        #expect(bench.next() == nil)
    }

    /// Nothing else tells of the visit: it is found out only when the hour is over.
    @Test func aVisitThatNobodyToldOfCountsToo() {
        var bench = Self.afterABuild()
        bench.tell(Self.build, Self.build2)
        bench.pass(1000)
        (bench.isLocked, bench.touched) = (false, bench.now)
        bench.pass(2600)
        #expect(bench.next() == nil && bench.asked == 2)
    }

    @Test func theSameBuildIsToldOnceUntilSomebodyIsAtTheMac() {
        var bench = Self.afterABuild()
        bench.pass(3600)
        bench.tell()
        bench.tell(Self.build)
        bench.pass(30)
        #expect(bench.next() == nil)
        bench.tell(Self.build, Self.build2)
        bench.pass(30)
        #expect(bench.next() == .send(PhoneMessage(Self.build2.fact)), "what is not told begins no hour")
        (bench.isLocked, bench.touched) = (false, bench.now + .seconds(1))
        bench.pass(1)
        bench.lock()
        bench.tell()
        bench.tell(Self.build)
        bench.pass(30)
        #expect(bench.next() == .send(PhoneMessage(Self.build.fact)))
    }

    /// GitHub tells when the review was asked for, and another time is another one. GitLab tells nothing, so there it is the same.
    @Test(arguments: [(1000, 20_000, true), (1000, 1000, false), (nil, nil, false)] as [(Double?, Double?, Bool)], [true, false])
    func aReviewThatIsAskedForAgainIsAnotherOne(times: (first: Double?, second: Double?, isOther: Bool), wasGone: Bool) {
        var bench = Bench()
        bench.isLocked = true
        func review(_ began: Double?) -> Notice { Notice(about: "review", Self.review.fact, began: began) }
        bench.tell(review(times.first))
        bench.pass(30)
        #expect(bench.next() == .send(PhoneMessage(Self.review.fact)))
        bench.watch.sent(at: bench.now)
        if wasGone { bench.tell() } // given, from the phone
        bench.pass(4 * 3600)
        bench.tell(review(times.second), new: [review(times.second)])
        bench.pass(30)
        #expect(bench.next() == (times.isOther ? .send(PhoneMessage(Self.review.fact)) : nil))
    }

    /// A host may leave something out of one answer. The hub does not call it new when it is back within ten minutes.
    @Test(arguments: [build2, review], [(599.0, 1, false), (599, 3000, false), (600, 1, true)] as [(Double, Double, Bool)])
    func whatIsKeptAndMissingForAWhileIsToldOnceItIsBack(notice: Notice, gap: (lasts: Double, toTheEnd: Double, isLost: Bool)) {
        var bench = Self.afterABuild()
        bench.pass(3600 - gap.lasts - gap.toTheEnd)
        bench.tell(Self.build, notice)
        bench.tell(Self.build)
        #expect(bench.next() == nil, "nothing is waited for")
        bench.pass(gap.lasts - 1)
        bench.tell(Self.build) // another answer without it
        bench.pass(1)
        bench.tell(Self.build, notice, new: [])
        bench.pass(max(gap.toTheEnd, 30))
        if !gap.isLost, gap.toTheEnd > 30 { #expect(bench.next() == .send(PhoneMessage(notice.fact))) }
        else { #expect(bench.next() == (gap.isLost ? nil : .send(PhoneMessage(notice.fact)))) }
        #expect(bench.next() == nil)
    }

    @Test func whatIsMissingWhenTheHourIsOverIsToldWhenItIsBack() {
        var bench = Self.afterABuild()
        bench.tell(Self.build, Self.build2)
        bench.pass(3500)
        bench.tell(Self.build)
        bench.pass(200)
        #expect(bench.next() == nil)
        bench.tell(Self.build, Self.build2, new: [])
        #expect(bench.next() == .send(PhoneMessage(Self.build2.fact)))
    }

    /// It failed again meanwhile, or there was somebody who has seen it: then it counts from there, or not at all.
    @Test(arguments: [true, false], [true, false]) func whatIsBackIsNewOnlyIfTheHubSaysSo(isNew: Bool, isAway: Bool) {
        var bench = Self.afterABuild()
        bench.tell(Self.build, Self.build2)
        bench.pass(100)
        bench.tell(Self.build)
        (bench.isLocked, bench.touched) = (false, bench.now)
        bench.pass(100)
        bench.lock()
        bench.isLocked = isAway
        bench.pass(1)
        bench.tell(Self.build, Self.build2, new: isNew ? [Self.build2] : [])
        bench.pass(30)
        #expect(bench.next() == (isNew && isAway ? .send(PhoneMessage(Self.build2.fact)) : nil))
    }

    /// Whoever waits is not kept: their time tells whether it is the same, and the hub need not call it new.
    @Test func onlyBuildsAndReviewsAreHeldWhileTheyAreMissing() {
        var bench = Bench()
        bench.isLocked = true
        bench.tell(Self.failed)
        bench.tell()
        bench.tell(Self.failed, new: [])
        bench.pass(30)
        #expect(bench.next() == nil)
    }

    /// The clock of a Mac that was started anew is behind what was told.
    @Test(arguments: [true, false]) func afterANewStartTheHourGoesOn(isOfTheMac: Bool) throws {
        let told = Self.afterABuild().watch.told, now = isOfTheMac ? Self.start - .seconds(1000) : Self.start + .seconds(40)
        #expect(try JSONDecoder().decode(Told.self, from: JSONEncoder().encode(told)) == told && !told.isEmpty)
        var watch = Watch(told: told.afterAStart(at: now))
        watch.hear(new: [Self.build2], all: [Self.build2], at: now) { true }
        #expect(watch.next(at: now + .seconds(30), { Absence(isLocked: true, idle: .zero) }, isWanted: { _ in true }) == (isOfTheMac ? .send(PhoneMessage(Self.build2.fact)) : .wait(until: Self.start + .seconds(3630))))
    }

    @Test func whatAnEarlierVersionHasKeptIsRead() throws {
        var told = Told()
        told.tell(failureOf: "a", nil, at: Self.start)
        let text = String(decoding: try JSONEncoder().encode(told), as: UTF8.self)
        #expect(!text.contains("code"), "as it was written before")
        #expect(try JSONDecoder().decode(Told.self, from: Data(text.utf8)).hasFailure(of: "a", nil))
        // As 0.11.0 has written it: one wait, one build and a message of builds.
        let kept = #"{"waits":{"f8de0fc8ccd6fd3b9a8fbd9a":{"began":1000,"at":AT,"count":3}},"failures":{"BUILD":AT},"code":AT}"#
        let at = String(decoding: try JSONEncoder().encode(Self.start), as: UTF8.self), build = SHA256.hash(data: Data("build ".utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
        let read = try JSONDecoder().decode(Told.self, from: Data(kept.replacing("AT", with: at).replacing("BUILD", with: build).utf8))
        #expect(read.hasFailure(of: "build", nil) && read.codeRestEnds == Self.start + .seconds(3600) && !read.hasFailure(of: "review", nil, asked: 1000))
    }

    // MARK: Several

    @Test func severalAtOnceAreOneMessage() {
        var bench = Bench()
        bench.isLocked = true
        bench.tell(Self.failed, Self.waits, Self.other)
        bench.pass(30)
        #expect(bench.next() == .send(Self.shop, more: 2), "who waits comes before what has failed")
        #expect(bench.next() == nil)
    }

    @Test func ofFailuresAloneTheFirstIsNamed() {
        var bench = Bench()
        bench.isLocked = true
        bench.tell(Self.failed, Notice(about: "b", PhoneFact(.claude, .failed(nil))))
        bench.pass(30)
        #expect(bench.next() == .send(Self.stop, more: 1))
    }

    @Test func noMoreAreCountedThanTheRelayTakes() {
        var bench = Bench()
        bench.isLocked = true
        let many = (0..<15).map { Notice(about: "\($0)", Self.codex) }
        bench.watch.hear(new: many, all: many, at: bench.now) { true }
        bench.pass(30)
        #expect(bench.next() == .send(Self.codex, more: 9))
        #expect(bench.next() == nil)
    }

    @Test func betweenTwoThereAreTenSecondsAndWhatComesThenIsOne() {
        var bench = Bench()
        bench.isLocked = true
        bench.tell(Self.waits)
        bench.pass(1)
        bench.tell(Self.waits, Self.other)
        bench.pass(2)
        bench.tell(Self.waits, Self.other, Notice(about: "c", Self.edit))
        bench.pass(27)
        #expect(bench.next() == .send(Self.shop, more: 0))
        bench.pass(1)
        bench.watch.sent(at: bench.now) // it took a second
        #expect(bench.next() == bench.at(41))
        bench.pass(9.999)
        #expect(bench.next() == bench.at(41))
        bench.pass(0.001)
        #expect(bench.next() == .send(Self.codex, more: 1))
    }

    // MARK: What is wanted

    @Test func whatIsNotWantedWaitsForNothing() {
        var bench = Bench()
        bench.isLocked = true
        bench.wanted = { $0 == Self.stop }
        bench.tell(Self.waits, Self.failed)
        #expect(bench.next() == bench.at(30))
        bench.pass(30)
        #expect(bench.next() == .send(Self.stop, more: 0))
        #expect(bench.next() == nil)
        bench.wanted = { _ in true }
        #expect(bench.next() == .send(Self.shop, more: 0), "switched on while it still waits")
    }
}
