@testable import AgentsFeature
import Core
import Foundation
@testable import HubKit
import Testing
import TestSupport

struct AnswerSheetTests {
    @Test func aQuestionThatTakesOneHasTheLastMark() throws {
        var sheet = try #require(AnswerSheet([.test()]))
        #expect(sheet.isOneClick && !sheet.isMarked && sheet.choices == nil)
        sheet.mark(0)
        sheet.mark(2)
        #expect(sheet.isMarked(2) && !sheet.isMarked(0) && sheet.choices?.places == [[2]])
        sheet.mark(2)
        #expect(sheet.choices?.places == [[2]], "a radio button is not turned off")
    }

    @Test func oneThatTakesSeveralTurnsMarksOnAndOff() throws {
        var sheet = try #require(AnswerSheet([.test(several: true)]))
        #expect(!sheet.isOneClick)
        for option in [2, 0, 1, 1] { sheet.mark(option) }
        #expect(sheet.choices?.places == [[0, 2]])
        sheet.mark(0)
        sheet.mark(2)
        #expect(!sheet.isMarked && sheet.choices == nil)
    }

    @Test func anOptionThatIsNotThereIsNoMark() throws {
        var sheet = try #require(AnswerSheet([.test()]))
        sheet.mark(3)
        sheet.mark(-1)
        #expect(!sheet.isMarked)
        #expect(AnswerSheet([]) == nil)
    }

    @Test func goesOnOnlyFromAnAnswerAndKeepsTheMarks() throws {
        var sheet = try #require(AnswerSheet([.test("A"), .test("B", several: true)]))
        #expect(!sheet.isOneClick && sheet.isAtFirst && !sheet.isAtLast)
        sheet.turnBack()
        sheet.turnOn()
        #expect(sheet.place == 0)
        sheet.mark(1)
        #expect(sheet.choices == nil)
        sheet.turnOn()
        #expect(sheet.question.text == "B" && sheet.isAtLast && !sheet.isAtFirst && !sheet.isMarked)
        sheet.mark(0)
        sheet.turnOn()
        #expect(sheet.place == 1 && sheet.choices?.places == [[1], [0]])
        sheet.turnBack()
        #expect(sheet.place == 0 && sheet.isMarked(1))
    }
}

@MainActor @Suite(.timeLimit(.minutes(1)))
struct AskStoreTests {
    private let desk = Desk()
    private var store: RequestStore { desk.store }
    private let plan = Ask.plan(Plan(text: "1. a", file: "/p.md"))

    private func front(_ ask: Ask, _ reply: FakeReply, isRead: Bool = true) async -> RequestID {
        let id = await desk.ask(ask, reply: reply)
        #expect(await desk.isFront(id))
        if isRead { store.reachedEnd(of: id) }
        desk.pass()
        return id
    }

    private func answer(_ places: [Set<Int>], _ questions: [Question]) throws -> Answer { .chosen(try #require(Choices(places, of: questions))) }

    private var isSending: Bool { if case .sending = store.front?.kind { true } else { false } }

    private func nothingWentOut(_ reply: FakeReply) async -> Bool {
        try? await Task.sleep(for: .milliseconds(50))
        return reply.sent.isEmpty && !reply.isReleased && !isSending
    }

    @Test func aClickOnAnOptionOfTheOnlyQuestionIsTheAnswer() async throws {
        let reply = FakeReply(), id = await front(.questions([.test()]), reply)
        desk.press(.mark(1, page: 0), id)
        #expect(isSending && store.progress?.sheet?.isMarked(1) == true, "the card shows what is on its way")
        desk.press(.mark(2, page: 0), id)
        #expect(await desk.isFront(nil))
        #expect(reply.sent == [try answer([[1]], [.test()])])
    }

    @Test func marksAreSentOnlyByTheirButton() async throws {
        let questions = [Question.test(several: true)], reply = FakeReply(), id = await front(.questions(questions), reply)
        desk.press(.send, id)
        desk.press(.mark(2, page: 0), id)
        desk.press(.mark(0, page: 0), id) // nothing has moved: at once
        #expect(await nothingWentOut(reply))
        desk.press(.send, id)
        #expect(await desk.isFront(nil))
        #expect(reply.sent == [try answer([[0, 2]], questions)])
    }

    @Test func severalQuestionsGoOneAfterTheOther() async throws {
        let questions = [Question.test("A"), .test("B", several: true), .test("C")], reply = FakeReply(), id = await front(.questions(questions), reply)
        desk.press(.next, id)
        #expect(store.progress?.page == 0, "it has no answer yet")
        desk.press(.mark(1, page: 0), id)
        desk.press(.send, id)
        #expect(await nothingWentOut(reply))
        desk.press(.next, id)
        #expect(store.progress?.page == 1 && !store.isRead, "each has to be read")
        store.reachedEnd(of: id, page: 1)
        desk.press(.mark(0, page: 1), id)
        #expect(store.progress?.sheet?.isMarked == false, "a double click does not reach the next question")
        desk.pass()
        desk.press(.mark(0, page: 0), id)
        #expect(store.progress?.sheet?.isMarked == false, "a click on the one before is none on this one")
        desk.press(.mark(0, page: 1), id)
        desk.press(.back, id)
        #expect(store.progress?.page == 0 && store.isRead)
        desk.press(.next, id)
        #expect(store.progress?.page == 0, "the buttons are dead after going back too")
        for page in 1...2 {
            desk.pass()
            desk.press(.next, id)
            #expect(store.progress?.page == page)
        }
        desk.pass()
        store.reachedEnd(of: id, page: 2)
        desk.press(.send, id)
        #expect(await nothingWentOut(reply))
        desk.press(.mark(2, page: 2), id)
        #expect(await nothingWentOut(reply))
        desk.press(.send, id)
        #expect(await desk.isFront(nil))
        #expect(reply.sent == [try answer([[1], [0], [2]], questions)])
    }

    /// What was marked goes with the card: nobody has sent it.
    @Test func marksAreNotSentWhenTheTimeIsUp() async throws {
        let time = TestClock(), desk = Desk(time: time), store = desk.store, reply = FakeReply()
        let id = await desk.ask(.questions([.test(several: true)]), reply: reply)
        #expect(await desk.isFront(id))
        store.reachedEnd(of: id)
        desk.pass()
        desk.press(.mark(0, page: 0), id)
        #expect(store.progress?.sheet?.isMarked == true)
        #expect(await eventually { time.sleeping == 1 })
        time.advance(by: .seconds(600))
        #expect(await eventually { store.front?.kind == .notice(.timeIsUp) })
        #expect(store.front?.deadline == nil && store.front?.isAnswerable == false && reply.isReleased)
        desk.pass()
        desk.press(.send, id)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(reply.sent.isEmpty && store.front?.kind == .notice(.timeIsUp))
        desk.press(.leave, id)
        #expect(await desk.isFront(nil))
    }

    @Test func noOptionBeforeAllHaveBeenShown() async {
        let reply = FakeReply(), id = await front(.questions([.test("A"), .test("B")]), reply, isRead: false)
        store.reachedEnd(of: id, page: 1) // of another page
        desk.press(.mark(0, page: 0), id)
        #expect(!store.isRead && store.progress?.sheet?.isMarked == false)
        store.reachedEnd(of: id)
        desk.press(.mark(0, page: 0), id)
        desk.press(.next, id)
        #expect(store.progress?.page == 1 && !store.isRead, "nobody has seen it when that was said")
        #expect(await nothingWentOut(reply))
    }

    @Test(arguments: WorkMode.allCases) func aPlanIsApprovedOnceItWasRead(mode: WorkMode) async {
        let reply = FakeReply(), id = await front(plan, reply, isRead: false)
        desk.press(.approvePlan(mode), id)
        #expect(await nothingWentOut(reply))
        store.reachedEnd(of: id)
        desk.press(.approvePlan(mode), id)
        #expect(await desk.isFront(nil))
        #expect(reply.sent == [.approvePlan(mode)])
    }

    /// Another button stands under the pointer then.
    @Test func aModeChosenInTheSettingsShutsTheGateForAMoment() async {
        let reply = FakeReply(), id = await front(plan, reply)
        store.afterPlan = .asked
        store.afterPlan = .always(.auto)
        store.pressed(on: id)
        store.click(.approvePlan(.auto), on: id)
        store.pressEnded()
        #expect(await nothingWentOut(reply))
        desk.pass()
        desk.press(.approvePlan(.auto), id)
        #expect(await desk.isFront(nil))
        #expect(reply.sent == [.approvePlan(.auto)])
    }

    @Test func aPlanSaysHowItGoesOn() {
        func words(_ before: WorkMode?, _ rule: PlanRule = .asked) -> String { Plan(text: "p", file: "f", before: before).outlook(for: "Claude", by: rule) }
        #expect(words(nil) == "In Manual Claude asks before each edit, in Auto it goes on by itself.")
        #expect(words(.auto) == "Before the plan it worked in Auto. " + words(nil) && words(.manual).hasPrefix("Before the plan it worked in Manual. "))
        #expect(words(.acceptEdits) == "Before the plan it worked in Accept Edits. " + words(nil))
        #expect(words(.auto, .always(.manual)) == "After you approve, Claude asks before each edit." && words(.manual, .always(.auto)) == "After you approve, Claude goes on by itself.")
        #expect(words(.auto, .asBefore) == "After you approve, Claude goes on by itself, as before the plan.")
        #expect(words(.acceptEdits, .asBefore) == "After you approve, Claude edits files by itself and asks before most else, as before the plan.")
        #expect(words(nil, .asBefore) == words(nil), "then the user chooses")
    }

    @Test func eachRuleHasItsButtons() {
        func choices(_ rule: PlanRule, _ before: WorkMode?) -> [WorkMode] { rule.choices(for: Plan(text: "p", file: "f", before: before)) }
        for before in [nil, .manual, .auto, .acceptEdits] as [WorkMode?] {
            #expect(choices(.asked, before) == [.manual, .auto] && choices(.always(.auto), before) == [])
            #expect(choices(.asBefore, before) == before.map { [$0] } ?? [.manual, .auto])
        }
    }

    @Test func planningCanGoOnAtAGlance() async {
        let reply = FakeReply(), id = await front(plan, reply, isRead: false)
        desk.press(.keepPlanning, id)
        #expect(await desk.isFront(nil))
        #expect(reply.sent == [.keepPlanning])
    }

    /// A button that this kind of card does not have.
    @Test func aClickMeantForAnotherKindDoesNothing() async {
        let all: [CardAction] = [.allow, .deny, .approvePlan(.manual), .keepPlanning, .mark(0, page: 0), .next, .back, .send]
        func isOwn(_ action: CardAction, _ ask: Ask) -> Bool {
            switch (ask, action) {
            case (.leave, .allow), (.leave, .deny), (.plan, .approvePlan), (.plan, .keepPlanning), (.questions, .mark), (.questions, .next), (.questions, .back), (.questions, .send): true
            default: false
            }
        }
        for ask in [Ask.leave([.init(label: "command", text: "ls")]), .questions([.test()]), plan] {
            let reply = FakeReply(), id = await front(ask, reply)
            for action in all where !isOwn(action, ask) { desk.press(action, id) }
            #expect(await nothingWentOut(reply))
            desk.press(.leave, id)
            #expect(await eventually { reply.isReleased })
        }
    }

    @Test func aClickThatBeganElsewhereMarksNothing() async {
        let reply = FakeReply(), id = await front(.questions([.test()]), reply)
        store.pressed(on: RequestID())
        store.click(.mark(0, page: 0), on: id)
        #expect(await nothingWentOut(reply))
        store.moved()
        desk.press(.mark(0, page: 0), id)
        #expect(await nothingWentOut(reply))
        #expect(store.progress?.sheet?.isMarked == false)
    }

    /// The same questions once more are another request: nothing is marked on it.
    @Test func theNextCardBeginsWithoutMarks() async {
        let first = FakeReply(), second = FakeReply(), ask = Ask.questions([.test("A"), .test("B")])
        let a = await front(ask, first), b = await desk.ask(ask, reply: second)
        #expect(await eventually { store.count == 2 })
        desk.press(.mark(1, page: 0), a)
        desk.press(.next, a)
        #expect(store.progress?.page == 1)
        await desk.broker.leaveToAgent(a)
        #expect(await desk.isFront(b))
        #expect(store.progress == CardProgress(ask) && first.sent.isEmpty && second.sent.isEmpty)
    }

    /// Answered in the terminal, which Claude does not tell its hook: only the session's state does.
    @Test(arguments: [false, true])
    func aSessionThatGoesOnTakesTheOptionsAway(isPlan: Bool) async {
        let reply = FakeReply(), id = await front(isPlan ? plan : .questions([.test()]), reply)
        func session(_ activity: Session.Activity) -> Session {
            Session(id: SessionID(source: .test, value: "s"), name: "", folder: URL(filePath: "/"), activity: activity, since: .now + 1, processID: 1)
        }
        await desk.broker.update([session(.waiting)], of: .test)
        await desk.broker.update([session(.working)], of: .test)
        #expect(await eventually { store.front?.kind == .notice(.checkInAgent) })
        desk.pass()
        for action in [CardAction.mark(0, page: 0), .send, .approvePlan(.manual), .keepPlanning] { desk.press(action, id) }
        #expect(reply.sent.isEmpty && reply.isReleased)
        #expect(store.front?.title == (isPlan ? "Claude had a plan for you to approve" : "Claude had a question for you"))
    }
}

struct AskWordsTests {
    private func face(_ ask: Ask, _ kind: CardFace.Kind = .request(deadline: .now), folder: String = "~/shop") -> CardFace {
        CardFace(id: RequestID(), request: PermissionRequest(source: .test, sessionID: "s", folder: folder, tool: "ExitPlanMode", ask: ask), kind: kind)
    }

    @Test func eachKindHasItsWords() {
        let one = face(.questions([.test("secret")])), two = face(.questions([.test("secret"), .test("b")])), plan = face(.plan(Plan(text: "secret", file: "/secret.md")))
        #expect([one, two, plan].map(\.heading) == ["Question", "Questions", "Plan"])
        #expect([one, two, plan].map(\.title) == ["Claude has a question for you", "Claude has 2 questions for you", "Claude has a plan for you to approve"])
        #expect([one, two, plan].map(\.announcement) == ["Claude has a question for you", "Claude has a question for you", "Claude has a plan for you"])
        #expect(face(.questions([.test()]), .notice(.checkInAgent)).heading == "Claude")
    }

    /// What there is no room for above stands with the question or the plan.
    @Test func whatIsToBeReadIsAllThere() {
        #expect(face(.plan(Plan(text: "1. a", file: "/p.md"))).parts.isEmpty)
        #expect(face(.questions([.test()])).parts.isEmpty)
        let far = "/" + String(repeating: "f", count: Int(CardFace.longestFolder))
        for ask in [Ask.questions([.test()]), .plan(Plan(text: "a", file: "/p.md"))] { #expect(face(ask, folder: far).parts == [.init(label: "folder", text: far)]) }
    }

    @Test func onlyWordsThatStandAsTheyAreAreSetInTheSystemFont() {
        for text in ["Plain", "Куди?", "多个世界", "a → b — “c” 🙂", "שרת", "\u{634}", "⚠️ 👩‍💻 🇺🇦", "多，个", String(repeating: "x", count: ProseText.longest), String(repeating: "\n", count: ProseText.mostLines - 1)] { #expect(ProseText.isPlain(text), "\(text.prefix(20))") }
        for text in ["a\tb", "\u{FDFD}", "\u{12031}", String(repeating: "x", count: ProseText.longest + 1), String(repeating: "\n", count: ProseText.mostLines)] { #expect(!ProseText.isPlain(text), "\(text.prefix(20))") }
    }

    @Test func tellsWhatIsWrittenFromTheRight() {
        for text in ["a שרת", "\u{634}", "\u{FEB5}", "\u{FB2A}", "\u{10800}", "\u{1E900}"] { #expect(ProseText.turnsAround(text), "\(text)") }
        for text in ["", "a", "Куди — 多 ⚠️", "ก", "\u{FE0F}"] { #expect(!ProseText.turnsAround(text), "\(text)") }
    }
}
