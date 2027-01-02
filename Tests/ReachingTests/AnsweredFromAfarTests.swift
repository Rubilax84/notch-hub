import Foundation
import PhoneWords
import Presence
@testable import Reaching
import Testing

/// Whoever talks with an agent from afar gets each question at once. What says the same again and again has to rest.
struct AnsweredFromAfarTests {
    private static let start = SuspendingClock.now
    private func words(_ text: String) -> AskedQuestion? { AskedQuestion(shown: text) }

    /// Told of each, a minute apart. `nil` waits without a question.
    private func told(_ questions: String?...) -> Told { told(questions) }
    private func told(_ questions: [String?]) -> Told {
        var told = Told()
        for (minute, question) in questions.enumerated() { told.tell(waitOf: "a", asking: question.flatMap(words), began: Double(minute * 60), at: Self.start + .seconds(minute * 60)) }
        return told
    }

    @Test func anotherQuestionNeedsNoRest() {
        let told = told(nil, nil, nil)
        #expect(told.restEnds(of: "a", asking: nil) == Self.start + .seconds(120 + 600))
        #expect(told.restEnds(of: "a", asking: words("Which one?")) == nil)
    }

    @Test func theSameQuestionRestsAsBefore() {
        let told = told("Go on?", "Go on?", "Go on?")
        #expect(told.restEnds(of: "a", asking: words("Go on?")) == Self.start + .seconds(120 + 600) && told.restEnds(of: "a", asking: words("And now?")) == nil)
    }

    /// What was asked is remembered over what waits for leave, or a loop that does both would never rest.
    @Test func whatWaitsInBetweenIsNoAnswer() {
        #expect(told("Go on?", nil, "Go on?").restEnds(of: "a", asking: words("Go on?")) == Self.start + .seconds(120 + 600))
    }

    @Test func anAnswerBeginsTheCountAnew() {
        #expect(told(nil, nil, nil, "Which one?").restEnds(of: "a", asking: nil) == nil)
        #expect(told(nil, nil, nil, "Which one?", nil, nil).restEnds(of: "a", asking: nil) != nil)
    }

    @Test func manyInARowRestAllTheSame() {
        func rests(_ count: Int) -> Bool { told((0..<count).map { "Question \($0)?" }).restEnds(of: "a", asking: words("The next?")) != nil }
        #expect(!rests(Told.mostAnswered) && rests(Told.mostAnswered + 3))
    }

    @Test func aVisitAndCalmEndTheRow() {
        let many = (0..<(Told.mostAnswered + 3)).map { "Question \($0)?" }, last = Self.start + .seconds(60 * (many.count - 1))
        var visited = told(many), calm = told(many)
        visited.heardInput(.zero, before: last + .seconds(1))
        #expect(visited.restEnds(of: "a", asking: words("The next?")) == nil)
        for more in 1...4 { visited.tell(waitOf: "a", asking: words("Later \(more)?"), began: 9_000, at: last + .seconds(60 * more)) }
        #expect(visited.restEnds(of: "a", asking: words("The next?")) == nil, "the row begins anew too")
        calm.tell(waitOf: "a", asking: words("The next?"), began: 9_000, at: last + .seconds(7_200))
        #expect(calm.restEnds(of: "a", asking: words("One more?")) == nil)
    }

    @Test func itIsKeptAndWhatWasKeptBeforeIsRead() throws {
        let kept = try JSONDecoder().decode(Told.self, from: JSONEncoder().encode(told("Go on?", "Go on?", "Go on?")))
        #expect(kept.restEnds(of: "a", asking: words("Go on?")) != nil && kept.restEnds(of: "a", asking: words("Else?")) == nil)
        #expect(!String(decoding: try JSONEncoder().encode(kept), as: UTF8.self).contains("Go on"), "a digest, not the words")
        let old = String(decoding: try JSONEncoder().encode(told(nil, nil, nil)), as: UTF8.self)
        #expect(!old.contains("asked") && !old.contains("answered\":1"))
    }

    /// From what the hub tells to the message: three were told, and the next question comes after its half minute.
    @Test(arguments: [("Which one?", 30.0), ("Go on?", 600.0)]) func theNextQuestionIsSent(question: String, after seconds: Double) {
        var watch = Watch(told: { var told = Told(); for _ in 1...3 { told.tell(waitOf: "a", asking: words("Go on?"), began: 1, at: Self.start) }; return told }())
        watch.hear(new: [], all: [], at: Self.start) { true }
        let fact = PhoneFact(.claude, .waits(.question), asking: question), notice = Notice(about: "a", fact, began: 1_000)
        watch.hear(new: [notice], all: [notice], at: Self.start) { true }
        func next(_ at: Double) -> Watch.Step? { watch.next(at: Self.start + .seconds(at), { Absence(isLocked: true, idle: .seconds(9_999)) }, isWanted: { _ in true }) }
        if seconds > 30 { #expect(next(30) == .wait(until: Self.start + .seconds(seconds))) }
        #expect(next(seconds) == .send(PhoneMessage(fact)))
        // The watch has told of it with its words: after an answer whatever waits next needs no rest either.
        let later = PhoneFact(.claude, .waits(.command)), other = Notice(about: "a", later, began: 2_000)
        watch.hear(new: [other], all: [other], at: Self.start + .seconds(seconds + 20)) { true }
        #expect((next(seconds + 50) == .send(PhoneMessage(later))) == (question == "Which one?"))
    }
}
