@testable import ClaudeAdapter
import Core
import Foundation
import HookRequests
import Testing
import Transport

/// What a PermissionRequest hook of Claude Code 2.1.358 was given and what it was seen to take.
private func read(_ tool: String, _ input: String, client: String? = "cli", extra: String = "", session: String = #""session_id":"s","#) -> HookRequest {
    let json = #"{\#(extra)"hook_event_name":"PermissionRequest",\#(session)"cwd":"/work","permission_mode":"default","tool_name":"\#(tool)","tool_input":\#(input)}"#
    return ClaudeDialect().read(Envelope(body: Data(json.utf8), labels: client.map { ["CLAUDE_CODE_ENTRYPOINT": $0] } ?? [:]))! // Claude's is always shown
}

private func option(_ label: String, _ detail: String = "d") -> String { #"{"label":"\#(label)","description":"\#(detail)"}"# }

private func question(_ text: String = "Which color?", _ labels: [String] = ["Red", "Blue"], several: Bool = false) -> String {
    #"{"question":"\#(text)","header":"Color","options":[\#(labels.map { option($0) }.joined(separator: ","))],"multiSelect":\#(several)}"#
}

private func ask(_ questions: String..., client: String? = "cli", extra: String = "") -> HookRequest {
    read("AskUserQuestion", #"{"questions":[\#(questions.joined(separator: ","))]}"#, client: client, extra: extra)
}

private func isNotice(_ request: HookRequest) -> Bool {
    request.obstacle == .needsMoreThanYesOrNo && request.wording.bytes(for: .approvePlan(.manual)) == nil && request.wording is YesOrNo
}

struct ClaudeQuestionTests {
    private func questions(_ request: HookRequest) throws -> [Question] {
        guard case .questions(let questions) = request.request.ask else { throw Missing() }
        return questions
    }
    private struct Missing: Error {}

    private func answer(_ request: HookRequest, _ places: [Set<Int>]) throws -> String {
        let choices = try #require(Choices(places, of: try questions(request)))
        return String(decoding: try #require(request.wording.bytes(for: .chosen(choices))), as: UTF8.self)
    }

    private func told(_ request: HookRequest, _ places: [Set<Int>]) throws -> [String: String] {
        struct Printed: Decodable { let hookSpecificOutput: Output }
        struct Output: Decodable { let decision: Choice }
        struct Choice: Decodable { let updatedInput: Input }
        struct Input: Decodable { let answers: [String: String] }
        return try JSONDecoder().decode(Printed.self, from: Data(try answer(request, places).utf8)).hookSpecificOutput.decision.updatedInput.answers
    }

    @Test func readsAQuestionWithItsOptions() throws {
        let request = read("AskUserQuestion", #"{"questions":[{"question":"Which color?","header":"Color","options":[{"label":"Red","description":"Warm"},{"label":"Blue","description":""}],"multiSelect":true}]}"#)
        #expect(request.obstacle == nil && request.request.sessionID == "s" && request.request.folder == "/work")
        #expect(try questions(request) == [Question(topic: "Color", text: "Which color?", options: [.init(label: "Red", detail: "Warm"), .init(label: "Blue", detail: "")], takesSeveral: true)])
    }

    /// Word for word, as Claude was seen to take it: the questions as they came, and the label.
    @Test func answersWithTheQuestionsAsTheyCameAndTheLabel() throws {
        #expect(try answer(ask(question()), [[1]]) == #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow","updatedInput":{"answers":{"Which color?":"Blue"},"questions":[{"header":"Color","multiSelect":false,"options":[{"description":"d","label":"Red"},{"description":"d","label":"Blue"}],"question":"Which color?"}]}}}}"#)
    }

    @Test func sendsTheVeryQuestionsItGot() throws {
        let given = #"[{"question":"a/b — “q” \"x\" \\ é?","header":"H\u200b","options":[{"label":"1−2","description":"\ttab\nline"},{"label":"🙂 b","description":"\u202e"}],"multiSelect":false}]"#
        let sent = try JSONSerialization.jsonObject(with: Data(try answer(read("AskUserQuestion", #"{"questions":\#(given)}"#), [[0]]).utf8)) as? NSDictionary
        #expect(sent?.value(forKeyPath: "hookSpecificOutput.decision.updatedInput.questions") as? NSArray == (try JSONSerialization.jsonObject(with: Data(given.utf8)) as? NSArray))
    }

    /// Words in any language, with their dashes and what emoji stand among them, are shown as they are, and Claude gets the label it has asked with.
    @Test(arguments: ["1–2 дня", "«Так» — “yes”…", "Say 👍 or 👎 to it", "a\u{A0}b", "а", "שרת"])
    func showsAndSendsALabelAsItIs(label: String) throws {
        let request = ask(question("\(label)?", [label, "c"]))
        #expect(try questions(request)[0].text == "\(label)?" && questions(request)[0].options[0].label == label)
        let sent = try #require(try told(request, [[0]])["\(label)?"])
        #expect(sent.unicodeScalars.elementsEqual(label.unicodeScalars))
    }

    /// The words are for the person. Claude gets each byte back as it has written it.
    @Test(arguments: [("⚠️ Delete it", "Delete it", .warning), ("Ask 👩‍💻", "Ask", nil), ("🚀 Go 🎉🎉", "Go", nil), ("❌ No ✅", "No", .refusal)] as [(String, String, Question.Option.Tone?)])
    func emojiAroundWordsAreSentAndNotShown(label: String, shown: String, tone: Question.Option.Tone?) throws {
        let request = read("AskUserQuestion", #"{"questions":[{"question":"🤔 Which?","header":"🎨 Color","options":[{"label":"\#(label)","description":"✨ Bright 1️⃣"},{"label":"c","description":"💡"}],"multiSelect":true}]}"#)
        let read = try questions(request)[0]
        #expect(read == Question(topic: "Color", text: "Which?", options: [.init(label: shown, detail: "Bright", tone: tone), .init(label: "c", detail: "")], takesSeveral: true))
        let sent = try #require(try told(request, [[0, 1]])["🤔 Which?"])
        #expect(sent.unicodeScalars.elementsEqual("\(label), c".unicodeScalars))
        #expect(try answer(request, [[0]]).contains("✨ Bright 1️⃣"))
    }

    @Test(arguments: [
        (["⛔", "⛔️", "🛑", "❌", "🚫", "🔴"], .refusal), (["⚠️", "🟡", "🟠", "🚧"], .warning), (["✅", "✔️", "🟢"], .approval), (["ℹ️", "🔵", "💡"], .information),
        (["🚀", "👩‍💻", "1️⃣", "🚀 ❌", ""], nil),
    ] as [([String], Question.Option.Tone?)])
    func theFirstEmojiOfALabelTellsItsTone(emoji: [String], tone: Question.Option.Tone?) throws {
        for one in emoji {
            #expect(try questions(ask(question("q", ["\(one) Do it".trimmingCharacters(in: .whitespaces), "c"])))[0].options.map(\.tone) == [tone, nil], "\(one)")
        }
        #expect(try questions(ask(question("q", ["Do it ❌", "Do ⚠️ it", "Danger: delete", "✓ Done"])))[0].options.allSatisfy { $0.tone == nil }, "nothing is guessed from what stands elsewhere, or from words")
    }

    /// By words alone nobody could choose between them, and by the colour alone not everybody.
    @Test(arguments: [["✅ Tests", "❌ Tests"], ["✅ Tests", "Tests"], ["🚀 Go", "Go 🎉"], ["👩‍💻", "Ask"], ["a", "✅"]])
    func labelsThatDifferOnlyInEmojiAreANotice(labels: [String]) {
        #expect(isNotice(ask(question("q", labels))) && isNotice(ask(question("q", labels, several: true))))
    }

    @Test func aQuestionOfNothingButEmojiIsANotice() { #expect(isNotice(ask(question("🤔")))) }

    @Test func whatIsHiddenInADescriptionIsSpelledOut() throws {
        let request = read("AskUserQuestion", #"{"questions":[{"question":"q","header":"a\nb–","options":[{"label":"x","description":"1–\n\u202e2"},{"label":"y","description":""}],"multiSelect":false}]}"#)
        #expect(try questions(request)[0].topic == "a⟨U+000A⟩b–" && questions(request)[0].options[0].detail == "1–\n⟨U+202E⟩2")
    }

    /// Whoever chooses could not know which of the two it is.
    @Test(arguments: [["Yes", "Y\u{435}s"], ["1-2", "1–2"], ["é", "e\u{301}"], ["a b", "a\u{A0}b"], ["x", "A", "\u{FF21}"]])
    func twoLabelsThatLookTheSameAreANotice(labels: [String]) {
        #expect(isNotice(ask(question("q", labels))) && isNotice(ask(question("q", labels, several: true))))
        #expect(!isNotice(ask(question("q", Array(labels.dropLast()) + ["other"]))))
    }

    @Test(arguments: [
        ([0, 2], "Apple, Cherry"), ([2], "Cherry"), ([0, 1, 2], "Apple, Banana, Cherry"),
    ] as [(Set<Int>, String)])
    func joinsSeveralInTheirOrder(places: Set<Int>, words: String) throws {
        #expect(try told(ask(question("Which?", ["Apple", "Banana", "Cherry"], several: true)), [places]) == ["Which?": words])
    }

    @Test(arguments: [
        (0, #""Salt, pepper""#), (1, #""Say \"hi\"""#), (2, #""Back\\slash, c""#), (3, #"Back\slash; it's “so”/"#), (4, #""пара, 🙂""#),
    ])
    func quotesALabelThatCouldBeReadAsTwo(place: Int, words: String) throws {
        let labels = ["Salt, pepper", #"Say \"hi\""#, #"Back\\slash, c"#, #"Back\\slash; it's “so”/"#, "пара, 🙂", "Oil"]
        #expect(try told(ask(question("Which?", labels, several: true)), [[place, 5]]) == ["Which?": words + ", Oil"])
        #expect(try told(ask(question("Which?", labels, several: true)), [[place]]) == ["Which?": words])
    }

    @Test func oneAloneIsNeverQuoted() throws {
        #expect(try told(ask(question("Which?", ["Salt, pepper", #"Say \"hi\""#])), [[0]]) == ["Which?": "Salt, pepper"])
        #expect(try told(ask(question("Which?", ["Salt, pepper", #"Say \"hi\""#])), [[1]]) == ["Which?": #"Say "hi""#])
    }

    @Test func eachOfSeveralQuestionsHasItsOwnAnswer() throws {
        let request = ask(question("A?"), question("B?", ["x", "y"], several: true), question("C?"), question("D?"))
        #expect(try told(request, [[1], [0, 1], [0], [1]]) == ["A?": "Blue", "B?": "x, y", "C?": "Red", "D?": "Blue"])
    }

    @Test func answersNothingElse() throws {
        let request = ask(question()), other = try #require(Choices([[0]], of: try questions(ask(question("Which size?")))))
        for answer in [Answer.allow, .deny, .approvePlan(.manual), .keepPlanning, .chosen(other)] { #expect(request.wording.bytes(for: answer) == nil) }
    }

    @Test(arguments: [
        "{}", "7", #"{"questions":[]}"#, #"{"questions":7}"#, #"{"questions":[7]}"#,
        #"{"questions":[\#(question())],"answers":{}}"#, #"{"questions":[\#(question())],"metadata":{"source":"x"}}"#, #"{"question":[\#(question())]}"#,
        #"{"questions":[\#(["A", "B", "C", "D", "E"].map { question($0) }.joined(separator: ","))]}"#, // more than Claude asks
        #"{"questions":[\#(question()),\#(question())]}"#, // the answers go by the text
        #"{"questions":[\#(question("\\u00e9")),\#(question("e\\u0301"))]}"#,
        #"{"questions":[{"header":"h","options":[\#(option("a")),\#(option("b"))],"multiSelect":false}]}"#,
        #"{"questions":[{"question":"q","options":[\#(option("a")),\#(option("b"))],"multiSelect":false}]}"#,
        #"{"questions":[{"question":"q","header":"h","options":[\#(option("a")),\#(option("b"))]}]}"#,
        #"{"questions":[{"question":"q","header":"h","options":[\#(option("a")),\#(option("b"))],"multiSelect":1}]}"#,
        #"{"questions":[{"question":"q","header":"h","multiSelect":false}]}"#,
        #"{"questions":[{"question":"q","header":"h","options":[\#(option("a")),\#(option("b"))],"multiSelect":false,"kind":"text"}]}"#,
        #"{"questions":[{"question":"q","header":7,"options":[\#(option("a")),\#(option("b"))],"multiSelect":false}]}"#,
        #"{"questions":[{"question":"q","header":"h","options":[\#(option("a")),{"label":"b","description":"d","preview":"p"}],"multiSelect":false}]}"#,
        #"{"questions":[{"question":"q","header":"h","options":[\#(option("a")),{"label":"b"}],"multiSelect":false}]}"#,
        #"{"questions":[{"question":"q","header":"h","options":[\#(option("a")),{"label":7,"description":"d"}],"multiSelect":false}]}"#,
        #"{"questions":[{"question":"q","header":"h","options":[\#(option("a")),{"label":"b","description":null}],"multiSelect":false}]}"#,
        #"{"questions":[{"question":"q","header":"h","options":[\#(option("a")),"b"],"multiSelect":false}]}"#,
        #"{"questions":[\#(question("q", ["a"]))]}"#, #"{"questions":[\#(question("q", []))]}"#, #"{"questions":[\#(question("q", ["a", "a"]))]}"#,
    ])
    func whatIsNotUnderstoodToTheLastFieldIsANotice(input: String) { #expect(isNotice(read("AskUserQuestion", input))) }

    @Test(arguments: ["", " a", "a ", "a\\nb", "a\\u200bb", "a\\u202eb", "a\\u200db", "\\u00a0b", "a\\tb", "\\u2800"])
    func aTextThatClaudesOwnDialogWouldChangeIsANotice(text: String) {
        #expect(isNotice(ask(question(text))))
        #expect(isNotice(ask(question("q", ["a1", text]))))
    }

    @Test(arguments: ["claude-desktop", "sdk-cli", "", nil] as [String?])
    func onlyTheTerminalIsProvenForQuestions(client: String?) {
        #expect(isNotice(ask(question(), client: client)))
        #expect(isNotice(read("ExitPlanMode", #"{"plan":"p","planFilePath":"/p"}"#, client: client)))
    }

    @Test func oneOfAHelperOrAServerHasNotBeenSeen() {
        for extra in [#""agent_id":"a","#, #""mcp_server":{"name":"x"},"#] {
            #expect(isNotice(ask(question(), extra: extra)))
            #expect(isNotice(read("ExitPlanMode", #"{"plan":"p","planFilePath":"/p"}"#, extra: extra)))
        }
    }

    @Test func withoutASessionThereIsNoAnswering() {
        #expect(isNotice(read("AskUserQuestion", #"{"questions":[\#(question())]}"#, session: "")))
    }

    /// The names of its fields and the folder count too: "Color", "Which color?", "Red", "Blue", "d" twice, the tool and the folder.
    @Test(arguments: [(-1, true), (0, true), (1, false)])
    func aQuestionTooLongToShowIsANoticeWithoutItsText(over: Int, isShown: Bool) {
        let rest = "ColorWhich color?RedBlued".utf8.count + "AskUserQuestion".utf8.count + "/work".utf8.count
        let long = String(repeating: "x", count: HookRequest.textLimit - rest + over)
        let request = read("AskUserQuestion", #"{"questions":[{"question":"Which color?","header":"Color","options":[{"label":"Red","description":"\#(long)"},\#(option("Blue"))],"multiSelect":false}]}"#)
        #expect(request.obstacle == (isShown ? nil : .needsMoreThanYesOrNo))
        #expect((request.request.ask == .leave([])) != isShown)
    }
}

struct ClaudePlanTests {
    @Test func readsAPlanWithItsFile() {
        let request = read("ExitPlanMode", ##"{"plan":"# План — 1\n\n1. a\u200bb ⚠️\n","planFilePath":"/p/a\nb–.md"}"##)
        #expect(request.obstacle == nil && request.request.ask == .plan(Plan(text: "# План — 1\n\n1. a⟨U+200B⟩b ⚠️\n", file: "/p/a⟨U+000A⟩b⟨U+2013⟩.md")))
    }

    /// Word for word. The mode is always named, and is the one on the button: without one Claude goes back to that from before planning.
    @Test(arguments: [(WorkMode.manual, "default"), (.auto, "auto"), (.acceptEdits, "acceptEdits")]) func approvesItAsItCameInTheModeThatWasChosen(mode: WorkMode, word: String) throws {
        let request = read("ExitPlanMode", ##"{"plan":"# Plan\n1. a\u200bb","planFilePath":"/p.md"}"##)
        #expect(request.wording.bytes(for: .approvePlan(mode)).map { String(decoding: $0, as: UTF8.self) }
            == ##"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow","updatedInput":{"plan":"# Plan\n1. a\##u{200B}b","planFilePath":"/p.md"},"updatedPermissions":[{"type":"setMode","mode":"\##(word)","destination":"session"}]}}}"##)
        #expect(request.wording.bytes(for: .keepPlanning).map { String(decoding: $0, as: UTF8.self) }
            == #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"deny","message":"The user wants to keep planning. Ask what to change."}}}"#)
        let choices = try #require(Choices([[0]], of: [Question(topic: "", text: "", options: [.init(label: "", detail: "")], takesSeveral: false)]))
        for answer in [Answer.allow, .deny, .chosen(choices)] { #expect(request.wording.bytes(for: answer) == nil) }
    }

    @Test(arguments: [
        "{}", #"{"plan":"p"}"#, #"{"planFilePath":"/p"}"#, #"{"plan":"p","planFilePath":"/p","allowedPrompts":[]}"#, #"{"plan":" \n ","planFilePath":"/p"}"#,
        #"{"plan":7,"planFilePath":"/p"}"#, #"{"plan":"p","planFilePath":7}"#, #"{"plan":"p","planFilePath":""}"#, #"{"plan":"p","file":"/p"}"#,
    ])
    func whatIsNotUnderstoodIsANotice(input: String) { #expect(isNotice(read("ExitPlanMode", input))) }

    @Test func onlyOnePlanFitsItsTool() {
        #expect(isNotice(read("AskUserQuestion", #"{"plan":"p","planFilePath":"/p"}"#)))
        #expect(isNotice(read("ExitPlanMode", #"{"questions":[\#(question())]}"#)))
    }

    @Test func aPlanTooLongToShowIsANotice() {
        let request = read("ExitPlanMode", #"{"plan":"\#(String(repeating: "p", count: HookRequest.textLimit))","planFilePath":"/p"}"#)
        #expect(request.obstacle == .needsMoreThanYesOrNo && request.request.ask == .leave([]))
    }
}
