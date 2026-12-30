@testable import Core
import Foundation
import Testing

/// The question comes while the turn still goes on, and is open from its end to the next turn.
struct NextStepTests {
    private func at(_ time: Double) -> Date { Date(timeIntervalSince1970: time) }
    private func id(_ name: String = "a") -> SessionID { SessionID(source: AgentSource(name: "Claude"), value: name) }
    private func session(_ activity: Session.Activity, since: Double, _ name: String = "a", process: Int32 = 1) -> Session {
        Session(id: id(name), name: name, folder: URL(filePath: "/tmp"), activity: activity, since: at(since), processID: process)
    }
    private func step(at time: Double, _ question: String = "Which?", _ name: String = "a") -> NextStep { NextStep(session: id(name), moment: at(time), question: question) }

    private func play(_ tracker: inout SessionTracker, _ activity: Session.Activity, since: Double, now: Double? = nil) { tracker.update([session(activity, since: since)], at: at(now ?? since)) }
    private func question(_ tracker: SessionTracker) -> OpenQuestion? { tracker.sessions.first.flatMap { tracker.asked[$0.id] } }

    /// A turn from 5 to 10, in which it was asked at 9.
    private func asked() -> SessionTracker {
        var tracker = SessionTracker()
        play(&tracker, .working, since: 5)
        tracker.ask(step(at: 9))
        #expect(question(tracker) == nil, "the turn still goes on")
        play(&tracker, .idle, since: 10)
        return tracker
    }

    @Test func isOpenFromTheEndOfItsTurn() {
        var tracker = asked()
        #expect(question(tracker) == OpenQuestion(step(at: 9), isNews: true))
        play(&tracker, .idle, since: 10, now: 5000)
        #expect(question(tracker) != nil, "for as long as it takes")
        play(&tracker, .unknown, since: 10)
        #expect(question(tracker) == nil)
        play(&tracker, .idle, since: 10)
        #expect(question(tracker) != nil)
    }

    @Test(arguments: [Session.Activity.working, .waiting]) func aNewTurnEndsIt(activity: Session.Activity) {
        var tracker = asked()
        play(&tracker, activity, since: 20)
        #expect(question(tracker) == nil)
        play(&tracker, .idle, since: 30)
        #expect(question(tracker) == nil, "that turn has asked nothing")
    }

    @Test func aTurnThatNoListToldOfEndsItToo() {
        var tracker = asked()
        play(&tracker, .idle, since: 14)
        #expect(question(tracker) == nil)
        tracker = asked()
        tracker.ask(step(at: 13, "And now?"))
        play(&tracker, .idle, since: 14)
        #expect(question(tracker)?.step.question == "And now?", "but not the one that it has asked itself")
    }

    @Test func aLateListDoesNotTakeAwayTheQuestionOfItsOwnTurn() {
        var tracker = SessionTracker()
        play(&tracker, .idle, since: 1)
        tracker.ask(step(at: 9))
        play(&tracker, .working, since: 5, now: 9.1)
        play(&tracker, .idle, since: 10)
        #expect(question(tracker) != nil)
    }

    /// A permission in the middle of a turn begins no new one.
    @Test func aPermissionAfterItIsStillTheSameTurn() {
        var tracker = SessionTracker()
        play(&tracker, .working, since: 5)
        tracker.ask(step(at: 6))
        play(&tracker, .waiting, since: 7)
        play(&tracker, .working, since: 8)
        play(&tracker, .idle, since: 10)
        #expect(question(tracker) != nil)
    }

    @Test func isOpenWhileACommandStillRunsAndAfterwards() {
        var tracker = SessionTracker()
        play(&tracker, .working, since: 5)
        tracker.ask(step(at: 9))
        play(&tracker, .background, since: 10)
        #expect(question(tracker) != nil)
        play(&tracker, .idle, since: 40)
        #expect(question(tracker) != nil, "the end of the command is no turn")
        play(&tracker, .background, since: 41)
        #expect(question(tracker) == nil, "that was one")
    }

    @Test func isNoNewsOnceItWasSeen() {
        var tracker = SessionTracker()
        play(&tracker, .working, since: 5)
        tracker.ask(step(at: 9))
        tracker.markSeen()
        play(&tracker, .idle, since: 10)
        #expect(question(tracker)?.isNews == true, "there was nothing to see yet")
        tracker.markSeen()
        play(&tracker, .idle, since: 10)
        #expect(question(tracker)?.isNews == false)
    }

    @Test func onlyTheOneThatWasSeenIsPutAway() {
        var tracker = asked()
        tracker.putAway(step(at: 8))
        #expect(question(tracker) != nil)
        tracker.putAway(step(at: 9))
        #expect(question(tracker) == nil && tracker.finished[id()] != nil && tracker.hasPutAway)
        play(&tracker, .idle, since: 10)
        #expect(question(tracker) == nil, "a refresh")
        tracker.bringBack()
        #expect(question(tracker) != nil && !tracker.hasPutAway)
        tracker.putAway(step(at: 9))
        play(&tracker, .working, since: 20)
        #expect(!tracker.hasPutAway, "nothing to be had back once it is answered")
        tracker = asked()
        tracker.putAway(step(at: 9))
        tracker.ask(step(at: 9.5))
        #expect(question(tracker) != nil && !tracker.hasPutAway, "a new one was not put away")
    }

    @Test func theLastOneCounts() {
        var tracker = SessionTracker()
        play(&tracker, .working, since: 5)
        tracker.ask(step(at: 8, "First?"))
        tracker.ask(step(at: 9, "Second?"))
        play(&tracker, .idle, since: 10)
        #expect(question(tracker)?.step.question == "Second?")
    }

    @Test func aSessionThatIsGoneLeavesNothing() {
        var tracker = asked()
        tracker.update([], at: at(80))
        play(&tracker, .idle, since: 10, now: 81)
        #expect(question(tracker) == nil)
        tracker.ask(step(at: 100))
        tracker.update([], at: at(101))
        play(&tracker, .idle, since: 102)
        #expect(question(tracker) != nil, "it came just before the list")
    }

    @Test func thereIsAnEndToHowManyAreKept() {
        var steps = NextSteps()
        for time in 0...NextSteps.most { steps.add(step(at: Double(time), "?", "\(time)")) }
        #expect(steps.open(session(.idle, since: 0, "0")) == nil && steps.open(session(.idle, since: 0, "1")) != nil)
    }
}
