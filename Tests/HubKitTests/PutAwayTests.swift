import Foundation
@testable import HubKit
import Testing

@MainActor
struct PutAwayTests {
    private let now = Date(timeIntervalSince1970: 1_798_391_700)

    @Test func whatIsPutAwayStaysAwayUntilItIsSomethingElse() {
        let away = PutAway()
        away.put("a", "red", at: now)
        #expect(away.has("a", "red") && !away.has("a", "blue") && !away.has("b", "red"))
        #expect(away.has("a", "red", since: now), "it was not told then since when")
        away.put("a", "blue", at: now)
        #expect(away.has("a", "red") && away.has("a", "blue"), "two may want something of one thing")
    }

    @Test func theSameAnewIsNew() {
        let away = PutAway()
        away.put("a", "red", since: now - 60, at: now)
        #expect(away.has("a", "red", since: now - 60) && away.has("a", "red", since: now - 90) && away.has("a", "red") && !away.has("a", "red", since: now - 59))
        away.put("a", "red", since: now, at: now)
        #expect(away.has("a", "red", since: now) && away.marks.count == 1)
    }

    @Test func allOfItCanBeTakenBack() {
        var saved: [[PutAway.Mark]] = []
        let away = PutAway { saved.append($0) }
        away.takeBack()
        #expect(saved.isEmpty)
        for id in ["a", "b"] { away.put(id, "red", at: now) }
        away.takeBack()
        #expect(away.marks.isEmpty && saved.last == [])
    }

    @Test func forgetsWhatIsOverAndWhatIsOld() {
        var saved: [[PutAway.Mark]] = []
        let away = PutAway { saved.append($0) }
        for id in ["a", "b"] { away.put(id, "red", at: now) }
        away.forget(at: now) { _ in false }
        #expect(saved.count == 2, "nothing is written when nothing has changed")
        away.forget(at: now) { $0.id == "a" }
        #expect(!away.has("a", "red") && away.has("b", "red") && saved.last?.map(\.id) == ["b"])
        away.forget(at: now + 60 * 86_400 - 1) { _ in false }
        #expect(away.has("b", "red"))
        away.forget(at: now + 60 * 86_400) { _ in false }
        #expect(away.marks.isEmpty && saved.last == [])
        #expect(PutAway(saved[0]).has("a", "red"), "over a new start")
    }
}
