import Core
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
        return Set(tracker.finished.map(\.value))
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

    @Test func seenSessionsStaySeen() {
        var tracker = SessionTracker()
        tracker.update([session(.working)])
        tracker.update([session(.idle)])
        tracker.markSeen()
        tracker.update([session(.idle)])
        #expect(tracker.finished.isEmpty)
    }

    @Test func forgetsSessionsThatEnded() {
        var tracker = SessionTracker()
        tracker.update([session("a", .working), session("b", .working)])
        tracker.update([session("a", .idle), session("b", .idle)])
        tracker.update([session("b", .idle)])
        #expect(tracker.finished.map(\.value) == ["b"])
        #expect(tracker.sessions.map(\.id.value) == ["b"])
    }

    @Test func toleratesTheSameSessionTwice() {
        var tracker = SessionTracker()
        tracker.update([session(.working), session(.working)])
        tracker.update([session(.idle)])
        #expect(tracker.finished.map(\.value) == ["a"])
    }
}
