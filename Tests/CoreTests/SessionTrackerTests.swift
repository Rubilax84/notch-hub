@testable import Core
import Foundation
import Testing
import TestSupport

struct SessionTrackerTests {
    private func session(_ activity: Session.Activity) -> Session { session("a", activity) }

    private func session(_ id: String, _ activity: Session.Activity) -> Session {
        Session(id: SessionID(source: .test, value: id), name: id, folder: URL(filePath: "/tmp"), activity: activity, since: .distantPast, processID: 1)
    }

    private func finished(after steps: [Session.Activity]) -> Set<String> {
        var tracker = SessionTracker()
        for step in steps { tracker.update([session(step)]) }
        return Set(tracker.finished.keys.map(\.value))
    }

    @Test(arguments: [
        ([Session.Activity.idle], false),           // idle at launch is old news
        ([.working, .idle], true),
        ([.working, .idle, .idle], true),           // stays until seen
        ([.working, .idle, .unknown], true),
        ([.working, .idle, .working], false),
        ([.working, .idle, .waiting], false),
        ([.waiting, .idle], false),                 // a request turned down is not a finished turn
        ([.unknown, .idle], false),
        ([.working, .background], false),           // something of it still runs
        ([.working, .background, .idle], true),
        ([.working, .idle, .background], false),
    ])
    func finishesOnlyAfterWork(steps: [Session.Activity], expected: Bool) {
        #expect(finished(after: steps) == (expected ? ["a"] : []))
    }

    @Test func forgetsSessionsThatEnded() {
        var tracker = SessionTracker()
        tracker.update([session("a", .working), session("b", .working)])
        tracker.update([session("a", .idle), session("b", .idle)])
        tracker.update([session("b", .idle)])
        #expect(tracker.finished.keys.map(\.value) == ["b"])
        #expect(tracker.sessions.map(\.id.value) == ["b"])
    }

    @Test func toleratesTheSameSessionTwice() {
        var tracker = SessionTracker()
        tracker.update([session(.working), session(.working)])
        tracker.update([session(.idle)])
        #expect(tracker.finished.keys.map(\.value) == ["a"])
    }

    /// The busier one speaks, so that a result is neither there while it works elsewhere nor told anew with each list.
    @Test func openInTwoPlacesItIsDoneWhenBothAre() {
        for places in [[1, 2], [2, 1]] as [[Int32]] {
            var tracker = SessionTracker()
            func tell(_ one: Session, _ other: Session) { tracker.update(places == [1, 2] ? [one, other] : [other, one]) }
            tell(session("a", .working, since: 5), session("a", .waiting, since: 6, process: 2))
            tell(session("a", .working, since: 5), session("a", .idle, since: 9, process: 2))
            tell(session("a", .working, since: 5), session("a", .idle, since: 9, process: 2))
            #expect(tracker.finished.isEmpty)
            tell(session("a", .idle, since: 12), session("a", .idle, since: 9, process: 2))
            #expect(tracker.finished.values.map(\.ended) == [at(12)], "the later of two alike")
            tracker.clear(id("a"), ended: at(12))
            tell(session("a", .idle, since: 12), session("a", .idle, since: 9, process: 2))
            #expect(tracker.finished.isEmpty)
        }
    }

    // MARK: Until the user puts it away

    private func at(_ time: Double) -> Date { Date(timeIntervalSince1970: time) }
    private func id(_ name: String, on computer: String? = nil) -> SessionID { SessionID(source: AgentSource(name: "Claude", computer: computer), value: name) }

    private func session(_ name: String, _ activity: Session.Activity, since: Double, process: Int32 = 1, on computer: String? = nil) -> Session {
        Session(id: id(name, on: computer), name: name, folder: URL(filePath: "/tmp"), activity: activity, since: at(since), processID: process)
    }

    private final class Kept { var last: [TurnMarks.Mark] = []; var count = 0 }

    /// A turn from 5 to 10.
    private func done(_ kept: Kept = Kept(), on computer: String? = nil) -> SessionTracker {
        var tracker = SessionTracker(marks: TurnMarks(kept.last) { kept.last = $0; kept.count += 1 })
        tracker.update([session("a", .working, since: 5, on: computer)])
        tracker.update([session("a", .idle, since: 10, on: computer)])
        return tracker
    }

    @Test func whatWasSeenStaysAndIsNoNews() {
        var tracker = done()
        #expect(tracker.finished[id("a")] == FinishedTurn(ended: at(10), isNews: true))
        tracker.markSeen()
        tracker.update([session("a", .idle, since: 10)])
        #expect(tracker.finished[id("a")] == FinishedTurn(ended: at(10), isNews: false))
        tracker.update([session("a", .working, since: 20)])
        tracker.update([session("a", .idle, since: 21)])
        #expect(tracker.finished[id("a")]?.isNews == true, "another turn is news again")
    }

    @Test func whatIsPutAwayIsNotToldAgain() {
        var tracker = done()
        tracker.clear(id("a"), ended: at(10))
        #expect(tracker.finished.isEmpty)
        tracker.update([session("a", .idle, since: 10)])
        #expect(tracker.finished.isEmpty, "a refresh")
        tracker.update([])
        tracker.update([session("a", .idle, since: 10.4)])
        #expect(tracker.finished.isEmpty, "a line was lost, and the clock there is read anew")
        tracker.update([session("a", .working, since: 5.4)])
        tracker.update([session("a", .idle, since: 10.4)])
        #expect(tracker.finished.isEmpty, "the same turn from its beginning")
        tracker.update([session("a", .working, since: 11)])
        tracker.update([session("a", .idle, since: 12)])
        #expect(tracker.finished[id("a")] == FinishedTurn(ended: at(12), isNews: true), "another one, however short and soon")
    }

    @Test func aTurnThatEndsMuchLaterIsAnother() {
        var tracker = done()
        tracker.clear(id("a"), ended: at(10))
        tracker.update([session("a", .working, since: 9)]) // the clock of its server was put back
        tracker.update([session("a", .idle, since: 20.5)])
        #expect(tracker.finished.count == 1)
    }

    @Test func anOldClickClearsNothingNewer() {
        var tracker = done()
        tracker.clear(id("b"), ended: at(10))
        tracker.clear(id("a", on: "dev-vm"), ended: at(10))
        #expect(tracker.finished.count == 1, "of another session, or of the same id elsewhere")
        tracker.update([session("a", .idle, since: 13)]) // a turn so short that no list told of it
        tracker.clear(id("a"), ended: at(10))
        #expect(tracker.finished[id("a")]?.ended == at(13))
        tracker.update([session("a", .working, since: 20)])
        tracker.clear(id("a"), ended: at(13))
        tracker.update([session("a", .idle, since: 30)])
        tracker.clear(id("a"), ended: at(13))
        #expect(tracker.finished[id("a")]?.ended == at(30))
    }

    @Test(arguments: [Session.Activity.working, .waiting, .background]) func goingOnTakesItAwayForGood(activity: Session.Activity) {
        let kept = Kept()
        var tracker = done(kept)
        tracker.update([session("a", activity, since: 11)])
        #expect(tracker.finished.isEmpty && kept.last.isEmpty)
        tracker.update([])
        tracker.update([session("a", .idle, since: 10)])
        #expect(tracker.finished.isEmpty)
    }

    @Test func aLostLineOrANewStartTakesNothingAway() {
        let kept = Kept()
        for isNewStart in [false, true] {
            var tracker = done(kept, on: "dev-vm")
            if isNewStart { tracker = SessionTracker(marks: TurnMarks(kept.last)) } else { tracker.update([]) }
            #expect(tracker.finished.isEmpty)
            tracker.update([session("a", .unknown, since: 10, on: "dev-vm")])
            tracker.update([session("a", .idle, since: 19.9, on: "dev-vm")])
            #expect(tracker.finished[id("a", on: "dev-vm")]?.isNews == false, "there, and told only once")
        }
        for other in [session("a", .idle, since: 10), session("a", .idle, since: 10, process: 2, on: "dev-vm"), session("a", .idle, since: 20.1, on: "dev-vm"), session("b", .idle, since: 10, on: "dev-vm")] {
            var tracker = SessionTracker(marks: TurnMarks(kept.last))
            tracker.update([other])
            #expect(tracker.finished.isEmpty, "elsewhere, begun again, since another turn, or another one: \(other)")
        }
    }

    /// The Mac slept, or the line to a server was lost, and the turn ended meanwhile.
    @Test(arguments: [Session.Activity.working, .background])
    func aTurnThatEndedWhileNothingWasHeardIsNews(activity: Session.Activity) {
        func after(_ last: Session, from first: Session.Activity? = nil, silences: Int = 1) -> FinishedTurn? {
            var tracker = SessionTracker()
            tracker.update([session("a", first ?? activity, since: 5, on: "dev-vm"), session("b", .working, since: 5)])
            for _ in 0..<silences { tracker.update([session("b", .working, since: 5)]) }
            #expect(tracker.finished.isEmpty && tracker.sessions.count == 1, "nobody knows yet")
            tracker.update([last, session("b", .working, since: 5)])
            return tracker.finished.first?.value
        }
        #expect(after(session("a", .idle, since: 900, on: "dev-vm"))?.isNews == true)
        #expect(after(session("a", .idle, since: 900, on: "dev-vm"), silences: 3)?.ended == at(900))
        #expect(after(session("a", .idle, since: 900, process: 2, on: "dev-vm")) == nil, "it was begun again")
        #expect(after(session("a", .idle, since: 4, on: "dev-vm")) == nil, "it rests since before that")
        #expect(after(session("a", .working, since: 5, on: "dev-vm")) == nil, "it goes on")
        #expect(after(session("a", .idle, since: 900, on: "dev-vm"), from: .idle) == nil, "it did nothing before")
        #expect(after(session("a", .idle, since: 900, on: "dev-vm"), from: .waiting) == nil, "as when it is seen")
    }

    @Test func whatWasHeardOfAgainIsNotRemembered() {
        var tracker = SessionTracker()
        tracker.update([session("a", .working, since: 5)])
        tracker.update([])
        tracker.update([session("a", .idle, since: 10)])
        tracker.clear(id("a"), ended: at(10))
        tracker.update([])
        tracker.update([session("a", .idle, since: 40)])
        #expect(tracker.finished.isEmpty)
    }

    @Test func whatWasPutAwayStaysAwayOverANewStart() {
        let kept = Kept()
        var tracker = done(kept)
        tracker.clear(id("a"), ended: at(10))
        #expect(kept.last.map(\.isCleared) == [true])
        tracker = SessionTracker(marks: TurnMarks(kept.last))
        tracker.update([session("a", .idle, since: 10)])
        #expect(tracker.finished.isEmpty)
        tracker.update([session("a", .working, since: 5)])
        tracker.update([session("a", .idle, since: 10)])
        #expect(tracker.finished.isEmpty)
    }

    // MARK: What is kept

    @Test func itNamesNothingAndIsWrittenOnlyWhenItIsOther() throws {
        let kept = Kept()
        var tracker = done(kept, on: "dev-vm")
        for _ in 0..<3 { tracker.update([session("a", .idle, since: 10, on: "dev-vm"), session("Checkout", .working, since: 1)]) }
        #expect(kept.count == 1)
        tracker.clear(id("a", on: "dev-vm"), ended: at(10))
        tracker.clear(id("a", on: "dev-vm"), ended: at(10))
        #expect(kept.count == 2 && kept.last.count == 1)
        let written = String(decoding: try JSONEncoder().encode(kept.last), as: UTF8.self)
        #expect(!written.contains("dev-vm") && !written.contains("Claude") && kept.last[0].id.count == 16)
        #expect(try JSONDecoder().decode([TurnMarks.Mark].self, from: JSONEncoder().encode(kept.last)) == kept.last)
    }

    /// A server with any number of sessions neither pushes those of this Mac out, nor has the settings written once for each.
    @Test func eachComputerHasRoomOfItsOwnAndAListIsKeptOnce() {
        let kept = Kept()
        var tracker = SessionTracker(marks: TurnMarks { kept.last = $0; kept.count += 1 })
        func there(_ activity: Session.Activity, since: Double, count: Int = 200) -> [Session] { (0..<count).map { session("t\($0)", activity, since: since, on: "dev-vm") } }
        let here = session("here", .idle, since: 10)
        tracker.update([session("here", .working, since: 5)] + there(.working, since: 5), at: at(0))
        #expect(kept.count == 0)
        tracker.update([here] + there(.idle, since: 10), at: at(0))
        #expect(kept.count == 1 && kept.last.count == 201)
        var next = SessionTracker(marks: TurnMarks(kept.last, now: at(0)))
        next.update([here], at: at(0))
        #expect(next.finished.count == 1)
        tracker.update([here] + there(.idle, since: 10), at: at(1))
        #expect(kept.count == 1, "nothing is other")
        tracker.update([here] + there(.working, since: 20), at: at(2))
        #expect(kept.count == 2 && kept.last.count == 1)
        tracker.update(there(.working, since: 25, count: 250), at: at(26))
        tracker.update(there(.idle, since: 30, count: 250), at: at(31))
        #expect(kept.count == 3 && kept.last.count == 201 && kept.last.count { $0.computer == nil } == 1, "also when nothing is told of it")
    }

    @Test func whatIsLostOfOneServerDoesNotPushOutAnother() {
        var tracker = SessionTracker()
        let other = session("o", .working, since: 5, on: "other")
        tracker.update([other] + (0..<250).map { session("t\($0)", .working, since: 9, on: "dev-vm") }, at: at(9))
        tracker.update([], at: at(10))
        tracker.update([session("o", .idle, since: 20, on: "other")], at: at(30))
        #expect(tracker.finished.count == 1)
    }

    @Test(arguments: [(-1.0, 0.0), (0, 0), (5, 5), (1000, 1000), (1060, 1060), (1061, 0), (1e300, 0), (.infinity, 0), (-.infinity, 0), (.nan, 0)])
    func aTimeThatIsStillToComeIsNone(told: Double, seconds: Double) {
        #expect(Date(told: told, now: Date(timeIntervalSince1970: 1000)) == Date(timeIntervalSince1970: seconds))
    }

    @Test func itIsBoundedInNumberAndAge() {
        let kept = Kept(), many = (0..<250).map { "s\($0)" }
        var tracker = SessionTracker(marks: TurnMarks { kept.last = $0 })
        for name in many { // one after the other, so that the oldest is known
            tracker.update([session(name, .working, since: 5)], at: at(0))
            tracker.update([session(name, .idle, since: 10)], at: at(0))
        }
        #expect(kept.last.count == 200)
        func isThere(_ name: String, at now: Date) -> Bool {
            var next = SessionTracker(marks: TurnMarks(kept.last, now: now))
            next.update([session(name, .idle, since: 10)], at: now)
            return !next.finished.isEmpty
        }
        let month = 30 * 86_400.0
        #expect(!isThere("s49", at: at(0)) && isThere("s50", at: at(0)) && isThere("s249", at: at(month - 1)) && !isThere("s249", at: at(month)))
        tracker.update([session("new", .working, since: 5)], at: at(month))
        tracker.update([session("new", .idle, since: 10)], at: at(month))
        #expect(kept.last.count == 1, "the old ones go with the next that is noted")
    }
}
