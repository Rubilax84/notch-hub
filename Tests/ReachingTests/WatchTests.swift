import PhoneWords
import Presence
@testable import Reaching
import Testing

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
        init() { watch.hear(new: [], all: [], at: now) { false } }

        mutating func tell(_ all: Notice..., new: [Notice]? = nil) {
            let absence = absence
            watch.hear(new: new ?? all.filter { !self.all.contains($0) && !$0.isCard }, all: all, at: now) { Watch.isAway(absence) }
            self.all = all
        }

        mutating func pass(_ seconds: Double) { now += .milliseconds(Int(seconds * 1000)) }
        mutating func lock() {
            isLocked = true
            watch.lock(at: now)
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
        bench.pass(60)
        if wasSeenGone { bench.tell() }
        bench.tell(Self.again(Self.waits), new: isNew ? [Self.again(Self.waits)] : [])
        #expect(bench.next() == bench.at(120))
        bench.pass(30)
        #expect(bench.next() == .send(Self.shop, more: 0))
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
        // So for what has gone wrong, as long as it is there.
        (bench, same) = (Bench(), Self.again(Self.failed, after: wobble))
        bench.isLocked = true
        bench.tell(Self.failed)
        bench.pass(30)
        #expect(bench.next() == .send(Self.stop, more: 0))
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
        let kept = bench.watch.told.kept
        #expect(kept.count == (wasTold ? 1 : 0) && kept.keys.allSatisfy { $0.count == 24 && !$0.contains("a ") })
        for _ in 0..<3 {
            bench.watch = Watch(told: ToldWaits(kept))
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
        #expect(bench.next() == .send(Self.command, more: 0) && bench.watch.told.kept.isEmpty)
        bench.tell(Self.card, Self.waits)
        bench.tell()
        bench.tell(Self.waits, new: [])
        bench.pass(30)
        #expect(bench.next() == nil && bench.watch.told.kept.count == 1)
    }

    /// The same session asks again: its card is there a moment before the list tells of it.
    @Test func aCardOfAnotherWaitIsToldToo() {
        var bench = Bench()
        bench.isLocked = true
        bench.tell(Self.waits)
        bench.pass(30)
        #expect(bench.next() == .send(Self.shop, more: 0))
        bench.watch.sent(at: bench.now)
        bench.tell(Self.card, Self.waits, new: [])
        #expect(bench.next() == nil)
        bench.tell(Self.card, Self.again(Self.waits), new: [])
        bench.pass(30)
        #expect(bench.next() == .send(Self.command, more: 0))
    }

    @Test func onlyTheLastTwoHundredAreKept() {
        var told = ToldWaits()
        for place in 0..<201 { told.add("\(place)", began: Double(1000 + place * 20)) }
        #expect(told.kept.count == 200 && !told.has("0", began: 1000) && told.has("1", began: 1020) && told.has("200", began: 5000))
        told.add("200", began: 9000)
        #expect(told.kept.count == 200 && told.has("1", began: 1020) && !told.has("200", began: 5000) && told.has("200", began: 9000))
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

    /// Where nobody tells since when it waits, nobody can say whether it was told of in the last run.
    @Test(arguments: [true, false]) func withoutATimeItHasToBeNew(isNew: Bool) {
        var bench = Bench()
        bench.isLocked = true
        let waits = Notice(about: "a", Self.shop)
        bench.tell(waits, new: isNew ? [waits] : [])
        #expect(bench.next() == (isNew ? bench.at(30) : nil))
        bench.pass(30)
        #expect(bench.next() == (isNew ? .send(Self.shop, more: 0) : nil) && bench.watch.told.kept.isEmpty)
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

    @Test func aSecondFailureIsANewOne() {
        var bench = Bench()
        bench.isLocked = true
        bench.tell(Self.failed)
        bench.pass(30)
        #expect(bench.next() == .send(Self.stop, more: 0))
        bench.tell(Self.again(Self.failed), new: [Self.again(Self.failed)])
        bench.pass(30)
        #expect(bench.next() == .send(Self.stop, more: 0))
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
        bench.wanted = { $0.matter == Self.stop.matter }
        bench.tell(Self.waits, Self.failed)
        #expect(bench.next() == bench.at(30))
        bench.pass(30)
        #expect(bench.next() == .send(Self.stop, more: 0))
        #expect(bench.next() == nil)
        bench.wanted = { _ in true }
        #expect(bench.next() == .send(Self.shop, more: 0), "switched on while it still waits")
    }
}
