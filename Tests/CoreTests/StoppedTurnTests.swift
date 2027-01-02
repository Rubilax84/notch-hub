@testable import Core
import Foundation
import Testing
import TestSupport

/// The end of a turn is told by the lists, and that it was stopped by the agent. Either may come first.
struct StoppedTurnTests {
    private func at(_ time: Double) -> Date { Date(timeIntervalSince1970: time) }
    private func id(_ name: String = "a", on computer: String? = nil) -> SessionID { SessionID(source: AgentSource(name: "Claude", computer: computer), value: name) }

    private func session(_ activity: Session.Activity, since: Double, _ name: String = "a") -> Session {
        Session(id: id(name), name: name, folder: URL(filePath: "/tmp"), activity: activity, since: at(since), processID: 1)
    }

    private func stop(at time: Double, _ cause: StopCause = .tooManyRequests, _ id: SessionID? = nil) -> TurnStop {
        TurnStop(session: id ?? self.id(), moment: at(time), cause: cause)
    }

    private final class Kept { var last: [TurnMarks.Mark] = []; var count = 0 }

    /// A turn from 5 to 10.
    private func ended(_ kept: Kept = Kept(), after stop: TurnStop? = nil) -> SessionTracker {
        var tracker = SessionTracker(marks: TurnMarks(kept.last) { kept.last = $0; kept.count += 1 })
        tracker.update([session(.working, since: 5)])
        if let stop { tracker.stop(stop) }
        tracker.update([session(.idle, since: 10)])
        return tracker
    }

    @Test func whicheverIsToldFirst() {
        let stopped = FinishedTurn(ended: at(10), isNews: true, cause: .billing)
        var tracker = ended(after: stop(at: 9.98, .billing))
        #expect(tracker.finished == [id(): stopped])
        tracker = ended()
        #expect(tracker.finished == [id(): FinishedTurn(ended: at(10), isNews: true)])
        tracker.stop(stop(at: 10.03, .billing))
        #expect(tracker.finished == [id(): stopped])
        tracker.update([session(.idle, since: 10)])
        #expect(tracker.finished == [id(): stopped], "a refresh")
    }

    @Test(arguments: [(9.49, false), (9.5, true), (15, true), (15.01, false)])
    func onlyAWordOfThatTime(time: Double, isJoined: Bool) {
        #expect(ended(after: stop(at: time)).finished[id()]?.cause == (isJoined ? .tooManyRequests : nil))
        var tracker = ended()
        tracker.stop(stop(at: time))
        #expect(tracker.finished[id()]?.cause == (isJoined ? .tooManyRequests : nil))
    }

    /// Something was typed meanwhile: Claude begins with it at once, before its hook has said a word of the turn before.
    @Test func theNextTurnIsNotTheStoppedOne() {
        var tracker = SessionTracker()
        tracker.update([session(.working, since: 5)])
        tracker.update([session(.working, since: 10)])
        tracker.stop(stop(at: 10.02))
        #expect(tracker.finished.isEmpty, "it works")
        tracker.update([session(.idle, since: 11)])
        #expect(tracker.finished[id()] == FinishedTurn(ended: at(11), isNews: true))
        tracker.update([session(.working, since: 12)])
        tracker.update([session(.idle, since: 14)])
        #expect(tracker.finished[id()]?.cause == nil)
    }

    @Test func goingOnTakesItAwayAndTheNextEndIsDone() {
        var tracker = ended(after: stop(at: 10))
        tracker.update([session(.working, since: 12)])
        #expect(tracker.finished.isEmpty)
        tracker.update([session(.idle, since: 13)])
        #expect(tracker.finished[id()] == FinishedTurn(ended: at(13), isNews: true))
        tracker.update([session(.idle, since: 14)]) // a turn that no list told of, and nobody says it was stopped
        #expect(tracker.finished[id()]?.cause == nil)
    }

    @Test func twoStoppedOneAfterTheOtherHaveEachTheirOwnCause() {
        var tracker = ended(after: stop(at: 10))
        tracker.markSeen()
        tracker.update([session(.idle, since: 13)])
        #expect(tracker.finished[id()] == FinishedTurn(ended: at(13), isNews: false), "until its own word comes")
        tracker.stop(stop(at: 13.01, .signIn))
        #expect(tracker.finished[id()] == FinishedTurn(ended: at(13), isNews: true, cause: .signIn), "so short that no list told of it")
    }

    @Test func anotherSessionIsNotConcerned() {
        var tracker = ended()
        for other in [id("b"), id(on: "dev-vm"), SessionID(source: AgentSource(name: "Codex"), value: "a")] { tracker.stop(stop(at: 10, .billing, other)) }
        #expect(tracker.finished == [id(): FinishedTurn(ended: at(10), isNews: true)])
    }

    @Test(arguments: [Session.Activity.working, .waiting, .background, .unknown]) func oneThatDoesNotRestIsNotStopped(activity: Session.Activity) {
        var tracker = SessionTracker()
        tracker.update([session(activity, since: 10)])
        tracker.stop(stop(at: 10))
        #expect(tracker.finished.isEmpty)
    }

    /// The turn was over when only its command still ran.
    @Test func oneThatLeftACommandRunningIsToldWhenThatIsOver() {
        for (time, cause) in [(10.02, StopCause.other), (50, nil)] as [(Double, StopCause?)] {
            var tracker = SessionTracker()
            tracker.update([session(.working, since: 5)])
            tracker.update([session(.background, since: 10)])
            tracker.stop(stop(at: time, .other))
            #expect(tracker.finished.isEmpty)
            for _ in 0..<2 { tracker.update([session(.idle, since: 100)]) }
            #expect(tracker.finished[id()] == FinishedTurn(ended: at(100), isNews: true, cause: cause))
        }
    }

    @Test func oneSoShortThatNoListToldOfItIsKnownByTheWord() {
        for isWordFirst in [false, true] {
            var tracker = SessionTracker()
            tracker.update([session(.idle, since: 1)])
            if isWordFirst { tracker.stop(stop(at: 10.02)) }
            #expect(tracker.finished.isEmpty, "that end was another")
            tracker.update([session(.idle, since: 10)])
            if !isWordFirst { tracker.stop(stop(at: 10.02)) }
            #expect(tracker.finished[id()] == FinishedTurn(ended: at(10), isNews: true, cause: .tooManyRequests))
        }
    }

    // MARK: Seen, put away and kept

    @Test func whatWasSeenAsDoneIsNewsOnceItIsKnownToBeStopped() {
        var tracker = ended()
        tracker.markSeen()
        tracker.stop(stop(at: 13))
        #expect(tracker.finished[id()]?.isNews == true)
        tracker.markSeen()
        tracker.update([session(.idle, since: 10)])
        #expect(tracker.finished[id()] == FinishedTurn(ended: at(10), isNews: false, cause: .tooManyRequests), "and once only")
    }

    @Test func whatWasPutAwayStaysAway() {
        let kept = Kept()
        var tracker = ended(kept, after: stop(at: 10))
        tracker.clear(id(), ended: at(10))
        for _ in 0..<2 {
            tracker.update([session(.idle, since: 10)])
            #expect(tracker.finished.isEmpty)
            tracker.update([])
        }
        tracker = SessionTracker(marks: TurnMarks(kept.last))
        tracker.update([session(.idle, since: 10)])
        #expect(tracker.finished.isEmpty)
    }

    @Test func itIsStoppedStillAfterANewStart() throws {
        let kept = Kept()
        for isWordFirst in [true, false] {
            (kept.last, kept.count) = ([], 0)
            var tracker = ended(kept, after: isWordFirst ? stop(at: 10) : nil)
            if !isWordFirst { tracker.stop(stop(at: 10)) }
            #expect(kept.last.first?.cause == .tooManyRequests, "kept at once: no list may come after it")
            tracker.update([session(.idle, since: 10)])
            #expect(kept.count == (isWordFirst ? 1 : 2), "written only when it is other")
            let read = try JSONDecoder().decode([TurnMarks.Mark].self, from: JSONEncoder().encode(kept.last))
            var next = SessionTracker(marks: TurnMarks(read))
            next.update([session(.idle, since: 10)])
            #expect(next.finished == [id(): FinishedTurn(ended: at(10), isNews: false, cause: .tooManyRequests)])
            tracker.update([]) // a line was lost
            tracker.update([session(.idle, since: 10)])
            #expect(tracker.finished == next.finished)
        }
    }

    /// As the version before has written them, and as a later one may.
    @Test func marksOfOtherVersionsAreRead() throws {
        let kept = Kept()
        _ = ended(kept)
        let mark = try #require(String(data: JSONEncoder().encode(kept.last), encoding: .utf8))
        #expect(!mark.contains("cause"))
        func turn(_ text: String) throws -> FinishedTurn? {
            var next = SessionTracker(marks: TurnMarks(try JSONDecoder().decode([TurnMarks.Mark].self, from: Data(text.utf8))))
            next.update([session(.idle, since: 10)])
            return next.finished[id()]
        }
        #expect(try turn(mark) == FinishedTurn(ended: at(10), isNews: false))
        #expect(try turn(mark.replacing("\"isCleared\"", with: "\"cause\":\"moonPhase\",\"isCleared\"")) == FinishedTurn(ended: at(10), isNews: false, cause: .other))
    }

    @Test func theWordsAreBoundedInNumber() {
        var notes = StopNotes()
        for number in 0...64 { notes.add(stop(at: Double(number), .billing, id("s\(number)"))) }
        #expect(notes.stop(of: id("s0"), ended: at(0)) == nil && notes.stop(of: id("s1"), ended: at(1))?.cause == .billing && notes.stop(of: id("s64"), ended: at(64))?.cause == .billing)
    }

    // MARK: The way to whoever has the sessions

    @Test func whoComesLaterTakesThePlaceOfTheReaderBefore() async {
        let stops = TurnStops()
        stops.tell(stop(at: 1)) // to nobody
        let first = stops.stream()
        stops.tell(stop(at: 2))
        let second = stops.stream()
        stops.tell(stop(at: 3))
        #expect(await first.reduce(into: []) { $0.append($1) } == [stop(at: 2)], "and the first is over")
        var next = second.makeAsyncIterator()
        #expect(await next.next() == stop(at: 3))
    }
}
