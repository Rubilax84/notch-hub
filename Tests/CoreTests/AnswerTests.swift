@testable import Core
import Testing
import TestSupport

struct AnswerTests {
    private static func question(_ text: String, several: Bool = false) -> Question {
        Question(topic: "", text: text, options: [.init(label: "a", detail: ""), .init(label: "b", detail: ""), .init(label: "c", detail: "")], takesSeveral: several)
    }

    private let one = question("one"), several = question("several", several: true)

    @Test func choicesNameTheOptionsInTheirOrder() {
        #expect(Choices([[1]], of: [one])?.places == [[1]])
        #expect(Choices([[1], [2, 0]], of: [one, several])?.places == [[1], [0, 2]])
    }

    @Test func thereAreNoneThatTheQuestionsDoNotAllow() {
        #expect(Choices([], of: []) == nil)
        #expect(Choices([[0]], of: [one, several]) == nil, "one is left out")
        #expect(Choices([[0], [0], [0]], of: [one, several]) == nil)
        #expect(Choices([[0], []], of: [one, several]) == nil, "one is open")
        #expect(Choices([[0, 1]], of: [one]) == nil, "it takes one")
        #expect(Choices([[3]], of: [one]) == nil && Choices([[0, 3]], of: [several]) == nil && Choices([[-1]], of: [one]) == nil)
    }

    @Test func anAnswerFitsOnlyWhatWasAsked() throws {
        let chosen = Answer.chosen(try #require(Choices([[0]], of: [one]))), answers = [Answer.allow, .deny, chosen, .approvePlan(.manual), .keepPlanning]
        let fitting: [(Ask, [Answer])] = [
            (.leave([]), [.allow, .deny]), (.questions([one]), [chosen]), (.questions([several]), []), (.questions([one, one]), []),
            (.plan(Plan(text: "p", file: "f")), [.approvePlan(.manual), .keepPlanning]),
        ]
        for (ask, expected) in fitting { #expect(answers.filter { $0.fits(ask) } == expected) }
    }
}

@Suite(.timeLimit(.minutes(1)))
struct AskedBrokerTests {
    private let broker = RequestBroker()
    private let question = Question(topic: "t", text: "q", options: [.init(label: "a", detail: ""), .init(label: "b", detail: "")], takesSeveral: false)

    private func admitted(_ ask: Ask, _ reply: FakeReply, session: String = "s") async -> RequestID {
        let id = RequestID(), request = PermissionRequest(source: .test, sessionID: session, folder: "/tmp", tool: "T", ask: ask)
        await broker.admit(IncomingRequest(id: id, request: request, reply: reply))
        return id
    }

    private func cards() async -> [RequestCard] {
        var iterator = await broker.snapshots().makeAsyncIterator()
        return await iterator.next() ?? []
    }

    @Test func passesOnAnAnswerToWhatWasAsked() async throws {
        let chosen = Answer.chosen(try #require(Choices([[1]], of: [question])))
        for (ask, answer) in [(Ask.questions([question]), chosen), (.plan(Plan(text: "p", file: "f")), .approvePlan(.manual)), (.plan(Plan(text: "p", file: "f")), .keepPlanning)] {
            let reply = FakeReply(), id = await admitted(ask, reply)
            #expect(await broker.decide(id, answer) == .sent)
            #expect(await broker.decide(id, answer) == .gone)
            #expect(reply.sent == [answer])
        }
    }

    /// Nothing is sent, and the agent asks by itself.
    @Test func anAnswerToSomethingElseLetsTheAskerGo() async throws {
        let other = Question(topic: "t", text: "other", options: question.options, takesSeveral: false)
        for answer in [Answer.allow, .approvePlan(.manual), .chosen(try #require(Choices([[1]], of: [other])))] {
            let reply = FakeReply(), id = await admitted(.questions([question]), reply)
            #expect(await broker.decide(id, answer) == .gone)
            #expect(reply.sent.isEmpty && reply.isReleased)
            #expect(await cards().isEmpty)
        }
    }

    @Test func aQuestionIsLetGoWhenNobodyCanLook() async {
        let first = FakeReply(), second = FakeReply()
        _ = await admitted(.questions([question]), first)
        await broker.releaseAll()
        _ = await admitted(.plan(Plan(text: "p", file: "f")), second)
        await broker.setAccepting(false)
        #expect(first.isReleased && second.isReleased && first.sent.isEmpty && second.sent.isEmpty)
        #expect(await cards().isEmpty)
    }
}
