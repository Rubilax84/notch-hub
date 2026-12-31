@testable import AgentsFeature
import AppKit
import Core
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

/// Questions and plans in the real window. Within the other suite, so that no two of all these tests share the mouse and the time.
extension RequestCardTests {
    @MainActor @Suite(.serialized, .timeLimit(.minutes(1)))
    struct AskCardTests {
        private let stage = CardStage()
        private var desk: Desk { stage.desk }

        /// In front, at rest, its buttons still dead.
        private func show(_ ask: Ask, _ reply: FakeReply, reduceMotion: Bool = false) async throws -> (shell: NotchShell<AnyView>, panel: NotchPanel) {
            let shell = stage.shell(reduceMotion: reduceMotion)
            #expect(await desk.isFront(await desk.ask(ask, reply: reply)))
            try await stage.settle()
            return (shell, try stage.panel(shell))
        }

        private func value(_ title: String, in panel: NSPanel) -> String? { stage.button(title, in: panel)?.value(forKey: "accessibilityValue") as? String }
        private func chosen(_ places: [Set<Int>], _ questions: [Question]) throws -> [Answer] { [.chosen(try #require(Choices(places, of: questions)))] }

        @Test func aRealClickOnAnOptionAnswersOnce() async throws {
            let reply = FakeReply(), questions = [Question.test(detail: "Warm")], (shell, panel) = try await show(.questions(questions), reply)
            defer { stage.end(shell) }
            #expect(await eventually { stage.isOn("Blue, Warm", in: panel) == true && desk.store.isRead })
            #expect(value("Blue, Warm", in: panel) == "2 of 3")
            #expect(stage.button("Send", in: panel) == nil && stage.button("Next", in: panel) == nil && stage.button("Leave to Claude", in: panel) != nil)
            try await stage.click("Blue, Warm", in: panel)
            #expect(reply.sent.isEmpty, "the store's clock has not moved: the options are dead")
            desk.pass()
            try await stage.click("Blue, Warm", in: panel)
            #expect(await desk.isFront(nil))
            #expect(reply.sent == (try chosen([[1]], questions)))
            #expect(!panel.isKeyWindow, "the keyboard stays with the app in use")
        }

        @Test(.disabled("unstable: the last click was not taken twice in full runs, never alone")) func anOptionPressedOnOneCardIsNotTakenOnTheNext() async throws {
            let first = FakeReply(), second = FakeReply(), ask = Ask.questions([.test()]), (shell, panel) = try await show(ask, first)
            defer { stage.end(shell) }
            let front = try #require(desk.store.front?.id), next = await desk.ask(ask, reply: second)
            desk.pass()
            let point = try stage.middle(of: "Red", in: panel)
            stage.mouse(.leftMouseDown, at: point, in: panel)
            try await Task.sleep(for: .milliseconds(60))
            await desk.broker.leaveToAgent(front)
            #expect(await desk.isFront(next))
            try await stage.settle()
            desk.pass(.seconds(2))
            stage.mouse(.leftMouseUp, at: point, in: panel)
            try await Task.sleep(for: .milliseconds(100))
            #expect(first.sent.isEmpty && second.sent.isEmpty && desk.store.front?.id == next)
            try await stage.click("Red", in: panel)
            #expect(await eventually { second.sent.count == 1 })
        }

        /// An option held down from before the buttons were alive again.
        @Test func anOptionPressedTooEarlyDoesNothing() async throws {
            let reply = FakeReply(), (shell, panel) = try await show(.questions([.test()]), reply)
            defer { stage.end(shell) }
            let point = try stage.middle(of: "Red", in: panel)
            stage.mouse(.leftMouseDown, at: point, in: panel)
            try await Task.sleep(for: .milliseconds(60))
            desk.pass(.seconds(3))
            stage.mouse(.leftMouseUp, at: point, in: panel)
            try await Task.sleep(for: .milliseconds(100))
            #expect(reply.sent.isEmpty && desk.store.front != nil)
        }

        /// The way of the mouse through two questions, with what VoiceOver is told on it.
        @Test(.disabled("unstable: beside other suites its first click does not reach the card; alone it does")) func severalQuestionsAreMarkedAndSent() async throws {
            let questions = [Question.test("First?"), .test("Second?", ["x", "y"], several: true)], reply = FakeReply(), (shell, panel) = try await show(.questions(questions), reply)
            defer { stage.end(shell) }
            func says(_ words: String) -> Bool { AccessibleTree(panel).words.joined(separator: "|").contains(words) }
            #expect(await eventually { stage.isOn("Next", in: panel) == false && says("First?") && says("1 of 2") && value("Blue", in: panel) == "Not chosen, 2 of 3" })
            #expect(stage.button("Back", in: panel) == nil && stage.button("Send", in: panel) == nil)
            desk.pass()
            try await stage.click("Blue", in: panel)
            #expect(await eventually { value("Blue", in: panel) == "Chosen, 2 of 3" && value("Red", in: panel) == "Not chosen, 1 of 3" && stage.isOn("Next", in: panel) == true })
            #expect(stage.button("Blue", in: panel)?.value(forKey: "accessibilitySelected") as? Bool == true)
            try await stage.click("Next", in: panel)
            try await stage.settle()
            #expect(await eventually { says("Second?") && says("2 of 2") && !says("First?") && stage.isOn("Send", in: panel) == false && stage.isOn("Back", in: panel) == true })
            #expect(await eventually { desk.store.isRead })
            desk.pass()
            try await stage.click("y", in: panel)
            try await stage.click("x", in: panel)
            #expect(await eventually { value("y", in: panel) == "Chosen, 2 of 2" && value("x", in: panel) == "Chosen, 1 of 2" && stage.isOn("Send", in: panel) == true })
            #expect(reply.sent.isEmpty)
            desk.pass()
            try await stage.click("Send", in: panel)
            #expect(await eventually { reply.sent.count == 1 })
            #expect(reply.sent == (try chosen([[1], [0, 1]], questions)))
        }

        /// The whole row, and no button is smaller than a finger's or a tired hand's aim.
        @Test(arguments: [false, true])
        func whateverIsClickedIsTallEnough(isPlan: Bool) async throws {
            let (shell, panel) = try await show(isPlan ? .plan(Plan(text: "1. a", file: "/p")) : .questions([.test(several: true)]), FakeReply())
            defer { stage.end(shell) }
            for title in isPlan ? ["Leave to Claude", "Keep Planning", "Approve in Manual"] : ["Red", "Leave to Claude", "Send"] {
                _ = await eventually { stage.button(title, in: panel) != nil }
                let frame = try #require(stage.button(title, in: panel)?.value(forKey: "accessibilityFrame") as? NSValue).rectValue
                #expect(frame.height >= 28, "\(title): \(frame.height)")
                if title == "Red" { #expect(frame.width > 400) }
            }
        }

        /// Whoever does not see the colour hears it, and whoever cannot rely on it has a symbol.
        @Test func theToneOfAnOptionIsSaid() async throws {
            let options = Question.Option.Tone.allCases.map { Question.Option(label: "\($0)", detail: "d", tone: $0) } + [.init(label: "plain", detail: "")]
            let (shell, panel) = try await show(.questions([Question(topic: "", text: "Which?", options: options, takesSeveral: false)]), FakeReply())
            defer { stage.end(shell) }
            for name in ["Stop, refusal, d", "Warning, warning, d", "Good, approval, d", "Information, information, d", "plain"] {
                #expect(await eventually { stage.button(name, in: panel) != nil }, "\(name)")
            }
            for tone in Question.Option.Tone.allCases { #expect(NSImage(systemSymbolName: tone.symbol, accessibilityDescription: nil) != nil) }
            #expect(Set(Question.Option.Tone.allCases.map(\.symbol)).count == 4 && Set(Question.Option.Tone.allCases.map(\.color)).count == 4)
        }

        /// Chosen or not is told by the mark and the edge, and never by the colour, which stays that of the option.
        @Test func aChosenOptionKeepsItsToneAndSaysThatItIsChosen() async throws {
            let options = ["a", "b"].map { Question.Option(label: $0, detail: "", tone: .warning) }
            let (shell, panel) = try await show(.questions([Question(topic: "", text: "Which?", options: options, takesSeveral: true)]), FakeReply())
            defer { stage.end(shell) }
            #expect(await eventually { desk.store.isRead })
            desk.pass()
            try await stage.click("Warning, a", in: panel)
            #expect(await eventually { value("Warning, a", in: panel) == "Chosen, 1 of 2" && value("Warning, b", in: panel) == "Not chosen, 2 of 2" })
        }

        /// VoiceOver presses without a mouse.
        @Test func voiceOverCanChoose() async throws {
            let reply = FakeReply(), (shell, panel) = try await show(.questions([.test()]), reply)
            defer { stage.end(shell) }
            #expect(await eventually { stage.isOn("Green", in: panel) == true })
            desk.pass()
            try #require(stage.button("Green", in: panel)).perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
            #expect(await eventually { reply.sent.count == 1 })
            #expect(reply.sent == (try chosen([[2]], [.test()])))
        }

        @Test func allOptionsHaveToBeShownFirst() async throws {
            let long = Question.test(detail: String(repeating: "A long reason for it. ", count: 40)), reply = FakeReply()
            let (shell, panel) = try await show(.questions([long]), reply), name = "Red, \(long.options[0].detail)"
            defer { stage.end(shell) }
            desk.pass()
            #expect(!desk.store.isRead)
            #expect(stage.isOn(name, in: panel) == false)
            #expect(stage.button("More Below", in: panel) != nil)
            try await stage.click(name, in: panel)
            #expect(reply.sent.isEmpty && desk.store.front != nil)
            panel.scrollToEnd()
            #expect(await eventually { desk.store.isRead && stage.isOn(name, in: panel) == true && stage.button("More Below", in: panel) == nil })
        }

        @Test func aPlanHasToBeReadToItsEnd() async throws {
            let lines = ["# The *move*"] + (1...60).map { "\($0). Step \($0) with `code`" } + ["```", "\tgo  now  ", "```", "`שרת`"], text = lines.joined(separator: "\n"), reply = FakeReply()
            let (shell, panel) = try await show(.plan(Plan(text: text, file: "/plans/a.md")), reply)
            defer { stage.end(shell) }
            desk.pass()
            #expect(await eventually { AccessibleTree(panel).words.joined(separator: "|").contains("In Manual Claude asks before each edit, in Auto it goes on by itself.") })
            let words = Set(AccessibleTree(panel).words)
            for line in lines + ["Kept in /plans/a.md"] { #expect(words.contains(line), "\(line)") }
            #expect(!desk.store.isRead && stage.isOn("Approve in Manual", in: panel) == false && stage.isOn("Keep Planning", in: panel) == true)
            try await stage.click("Approve in Manual", in: panel)
            #expect(reply.sent.isEmpty)
            panel.scrollToEnd()
            #expect(await eventually { desk.store.isRead && stage.isOn("Approve in Manual", in: panel) == true })
            desk.pass()
            try await stage.click("Approve in Manual", in: panel)
            #expect(await eventually { reply.sent == [.approvePlan(.manual)] })
        }

        /// With a mode chosen in the settings there is one button, and the line above says which.
        @Test func aChosenModeLeavesOneButton() async throws {
            let reply = FakeReply(), (shell, panel) = try await show(.plan(Plan(text: "a", file: "/p.md", before: .manual)), reply)
            defer { stage.end(shell) }
            #expect(await eventually { stage.button("Approve in Auto", in: panel) != nil && stage.button("Approve in Manual", in: panel) != nil && stage.button("Approve Plan", in: panel) == nil })
            desk.store.afterPlan = .always(.auto)
            #expect(await eventually { stage.isOn("Approve Plan", in: panel) == true && stage.button("Approve in Manual", in: panel) == nil })
            #expect(AccessibleTree(panel).words.contains("After you approve, Claude goes on by itself."))
            desk.pass()
            try await stage.click("Approve Plan", in: panel)
            #expect(await eventually { reply.sent == [.approvePlan(.auto)] })
        }

        /// The mode from before is on the button itself, for it is not the same on each card.
        @Test func theModeFromBeforeIsNamedOnTheOnlyButton() async throws {
            let reply = FakeReply(), (shell, panel) = try await show(.plan(Plan(text: "a", file: "/p.md", before: .acceptEdits)), reply)
            defer { stage.end(shell) }
            #expect(await eventually { stage.button("Approve in Auto", in: panel) != nil && stage.button("Approve in Accept Edits", in: panel) == nil })
            desk.store.afterPlan = .asBefore
            #expect(await eventually { stage.isOn("Approve in Accept Edits", in: panel) == true && stage.button("Approve in Manual", in: panel) == nil && stage.button("Approve in Auto", in: panel) == nil })
            #expect(AccessibleTree(panel).words.contains("After you approve, Claude edits files by itself and asks before most else, as before the plan."))
            desk.pass()
            try await stage.click("Approve in Accept Edits", in: panel)
            #expect(await eventually { reply.sent == [.approvePlan(.acceptEdits)] })
        }

        /// The most text that can be shown, as a plan and as options.
        @Test func theLongestOpensWithoutADelay() async throws {
            let line = "- a step of the plan, with `code` and a reason for it\n"
            let plan = Ask.plan(Plan(text: String(repeating: line, count: 65_000 / line.utf8.count), file: "/p.md"))
            let ofShortLines = Ask.plan(Plan(text: String(repeating: "- `a` **b**\n", count: PlanText.mostRows), file: "/p.md")), ofMostLines = Ask.plan(Plan(text: String(repeating: "- a\n", count: 16_000), file: "/p.md"))
            let options = (0..<4).map { Question.Option(label: "\($0)", detail: String(repeating: line, count: 16_000 / line.utf8.count)) }
            for ask in [plan, ofShortLines, ofMostLines, .questions([Question(topic: "", text: "Which?", options: options, takesSeveral: false)])] {
                let shell = stage.shell(), start = ContinuousClock.now
                defer { stage.end(shell) }
                let id = await desk.ask(ask)
                #expect(await desk.isFront(id))
                let panel = try stage.panel(shell)
                panel.contentView?.layoutSubtreeIfNeeded()
                panel.displayIfNeeded()
                let took = start.duration(to: .now)
                print("LONGEST ask: \(took)")
                #expect(took < .milliseconds(1000))
                try await stage.settle()
                #expect(!desk.store.isRead)
                let scrolling = ContinuousClock.now
                panel.scrollToEnd()
                #expect(await eventually { desk.store.isRead })
                print("LONGEST ask scrolled: \(scrolling.duration(to: .now))")
                desk.pass()
                desk.press(.leave, id)
                #expect(await desk.isFront(nil))
            }
        }
    }
}
