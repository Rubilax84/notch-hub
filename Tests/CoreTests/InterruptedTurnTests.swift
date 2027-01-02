@testable import Core
import Foundation
import Testing

/// A turn that was broken off: by the user it leaves nothing, by anything else it was stopped. The word and the end may come in either order.
struct InterruptedTurnTests {
    private static let id = SessionID(source: AgentSource(name: "Claude"), value: "a")
    private var id: SessionID { Self.id }
    private func at(_ time: Double) -> Date { Date(timeIntervalSince1970: time) }
    private func session(_ activity: Session.Activity, since: Double) -> Session {
        Session(id: id, name: "a", folder: URL(filePath: "/tmp"), activity: activity, since: at(since), processID: 1)
    }

    private func byUser(at time: Double) -> TurnStop { TurnStop(session: id, moment: at(time), cause: .interrupted, isByUser: true) }
    private func byOther(at time: Double) -> TurnStop { TurnStop(session: id, moment: at(time), cause: .interrupted) }
    private func error(at time: Double) -> TurnStop { TurnStop(session: id, moment: at(time), cause: .billing) }

    private final class Kept { var last: [TurnMarks.Mark] = []; var count = 0 }
    private func tracker(_ kept: Kept) -> SessionTracker { SessionTracker(marks: TurnMarks(kept.last) { kept.last = $0; kept.count += 1 }) }

    /// A turn from 5 to 10, in which these were told before its end and those after it.
    private func ended(_ kept: Kept = Kept(), before: [TurnStop] = [], after: [TurnStop] = []) -> SessionTracker {
        var tracker = tracker(kept)
        tracker.update([session(.working, since: 5)])
        before.forEach { tracker.stop($0) }
        tracker.update([session(.idle, since: 10)])
        after.forEach { tracker.stop($0) }
        return tracker
    }

    @Test(arguments: [true, false]) func byTheUserItLeavesNothing(isWordFirst: Bool) {
        let kept = Kept()
        var tracker = ended(kept, before: isWordFirst ? [byUser(at: 10.06)] : [], after: isWordFirst ? [] : [byUser(at: 10.06)])
        #expect(tracker.finished.isEmpty)
        let count = kept.count
        for _ in 0..<2 { tracker.update([session(.idle, since: 10)]) }
        #expect(tracker.finished.isEmpty && kept.count == count, "nor later, and nothing is written again")
        var next = self.tracker(kept)
        next.update([session(.idle, since: 10)])
        #expect(next.finished.isEmpty, "nor after a new start")
    }

    /// A lost line to a server: the same turn is told again from its beginning, and the word is long gone.
    @Test func toldAgainFromItsBeginningItStillLeavesNothing() {
        let kept = Kept()
        _ = ended(kept, before: [byUser(at: 10.06)])
        var next = tracker(kept)
        next.update([session(.working, since: 5)])
        next.update([session(.idle, since: 10)])
        #expect(next.finished.isEmpty)
    }

    @Test(arguments: [true, false]) func byAnythingElseItWasStopped(isWordFirst: Bool) throws {
        let kept = Kept(), word = [byOther(at: 10.04)]
        let tracker = ended(kept, before: isWordFirst ? word : [], after: isWordFirst ? [] : word)
        #expect(tracker.finished == [id: FinishedTurn(ended: at(10), isNews: true, cause: .interrupted)])
        let read = try JSONDecoder().decode([TurnMarks.Mark].self, from: JSONEncoder().encode(kept.last))
        var next = SessionTracker(marks: TurnMarks(read))
        next.update([session(.idle, since: 10)])
        #expect(next.finished == [id: FinishedTurn(ended: at(10), isNews: false, cause: .interrupted)], "after a new start too")
    }

    /// Whoever waits has no work that ends: without the word nothing is told, as ever.
    @Test func atAPermission() {
        for (word, cause) in [(byUser(at: 10.06), nil), (byOther(at: 10.04), StopCause.interrupted)] as [(TurnStop, StopCause?)] {
            var tracker = SessionTracker()
            tracker.update([session(.waiting, since: 8)])
            tracker.update([session(.idle, since: 10)])
            #expect(tracker.finished.isEmpty)
            tracker.stop(word)
            #expect(tracker.finished[id]?.cause == cause && tracker.finished.isEmpty == (cause == nil))
        }
    }

    // MARK: Which turn

    /// A message waited, or was typed at once: the next turn works already when the word comes.
    @Test func theNextTurnIsNotTheOneThatWasBrokenOff() {
        for word in [byUser(at: 10.05), byOther(at: 10.05)] {
            var tracker = SessionTracker()
            tracker.update([session(.working, since: 5)])
            tracker.update([session(.working, since: 10)])
            tracker.stop(word)
            #expect(tracker.finished.isEmpty && tracker.sessions.map(\.activity) == [.working])
            tracker.update([session(.idle, since: 14)])
            #expect(tracker.finished == [id: FinishedTurn(ended: at(14), isNews: true)])
        }
    }

    @Test(arguments: [(9.4, false), (9.6, true), (14.9, true), (15.1, false)]) func onlyWithinItsTime(time: Double, isJoined: Bool) {
        #expect(ended(after: [byUser(at: time)]).finished.isEmpty == isJoined && ended(before: [byUser(at: time)]).finished.isEmpty == isJoined)
    }

    @Test func theTurnAfterItIsDone() {
        var tracker = ended(before: [byUser(at: 10.06)])
        tracker.update([session(.working, since: 11)])
        tracker.update([session(.idle, since: 13)])
        #expect(tracker.finished == [id: FinishedTurn(ended: at(13), isNews: true)])
    }

    /// A command of before still runs. It was over for the user when only that did.
    @Test func whileACommandStillRuns() {
        for (word, cause) in [(byUser(at: 10.06), nil), (byOther(at: 10.06), StopCause.interrupted)] as [(TurnStop, StopCause?)] {
            var tracker = SessionTracker()
            tracker.update([session(.working, since: 5)])
            tracker.update([session(.background, since: 10)])
            tracker.stop(word)
            #expect(tracker.finished.isEmpty)
            for _ in 0..<2 { tracker.update([session(.idle, since: 100)]) }
            #expect(tracker.finished[id]?.cause == cause && tracker.finished.isEmpty == (cause == nil))
        }
    }

    // MARK: Beside an error

    @Test func anErrorOfTheSameTurnSaysMore() {
        for other in [byUser(at: 10.06), byOther(at: 10.06)] {
            for words in [[other, error(at: 10.05)], [error(at: 10.05), other]] {
                for split in 0...2 {
                    let tracker = ended(before: Array(words.prefix(split)), after: Array(words.dropFirst(split)))
                    #expect(tracker.finished == [id: FinishedTurn(ended: at(10), isNews: true, cause: .billing)], "\(split)")
                }
            }
        }
    }

    /// An error ends one turn, and two seconds later the user breaks the next one off.
    @Test func anErrorOfTheTurnBeforeSaysNothing() {
        var tracker = ended(after: [error(at: 10.05)])
        tracker.update([session(.working, since: 11)])
        tracker.stop(byUser(at: 12.06))
        tracker.update([session(.idle, since: 12)])
        #expect(tracker.finished.isEmpty)
    }

    @Test func oneThatWasPutAwayIsNotStoppedOnceMore() {
        var tracker = ended(after: [error(at: 10.05), byOther(at: 10.06)])
        tracker.clear(id, ended: at(10))
        tracker.update([session(.idle, since: 10)])
        #expect(tracker.finished.isEmpty)
    }

    // MARK: What it had asked

    private func question(at time: Double) -> NextStep { NextStep(session: id, moment: at(time), question: "Which?") }

    @Test(arguments: [true, false]) func aQuestionGoesWithTheTurnThatTheUserBrokeOff(isWordFirst: Bool) {
        var tracker = SessionTracker()
        tracker.update([session(.working, since: 5)])
        tracker.ask(question(at: 9.9))
        if isWordFirst { tracker.stop(byUser(at: 10.06)) }
        tracker.update([session(.idle, since: 10)])
        if !isWordFirst { tracker.stop(byUser(at: 10.06)) }
        #expect(tracker.asked.isEmpty && !tracker.hasPutAway)
        tracker.update([session(.working, since: 11)])
        tracker.ask(question(at: 12.9))
        tracker.update([session(.idle, since: 13)])
        #expect(tracker.asked[id]?.step == question(at: 12.9), "the next one is asked")
    }

    /// It was put away before the word came.
    @Test func nothingIsLeftToBringBack() {
        var tracker = SessionTracker()
        tracker.update([session(.working, since: 5)])
        tracker.ask(question(at: 9.9))
        tracker.update([session(.idle, since: 10)])
        tracker.putAway(question(at: 9.9))
        #expect(tracker.hasPutAway)
        tracker.stop(byUser(at: 10.06))
        #expect(!tracker.hasPutAway)
    }

    @Test func theWordsOfBothKindsAreBoundedAndForgotten() {
        var notes = StopNotes()
        let other = SessionID(source: id.source, value: "b")
        for stop in [error(at: 1), byUser(at: 2)] { notes.add(stop) }
        for number in 0..<62 { notes.add(TurnStop(session: SessionID(source: id.source, value: "s\(number)"), moment: at(10), cause: .other)) }
        #expect(notes.stop(of: id, ended: at(1)) == error(at: 1))
        notes.add(TurnStop(session: other, moment: at(3), cause: .interrupted, isByUser: true))
        #expect(notes.stop(of: id, ended: at(1)) == byUser(at: 2), "the oldest went, and only that")
        notes.add(error(at: 2))
        notes.forget(id)
        #expect(notes.stop(of: id, ended: at(2)) == nil && notes.stop(of: other, ended: at(3))?.isByUser == true)
    }
}
