import Core
import Foundation
import HookRequests
import VisibleText

/// The questions of `AskUserQuestion`, and how the answers to them are written: docs/questions.md.
///
/// Claude takes whatever a hook sends for the words of the user, even an answer to another question. So only what is understood to the
/// last field is read, and what goes back are the questions as they came, with labels of theirs.
struct ClaudeQuestions: AnswerWording {
    /// More than that Claude does not ask at once.
    private static let most = 4

    let questions: [Question]
    private let received: JSONValue
    /// In the same order.
    private let known: [Known]

    /// The words as they came. In `questions` some may be spelled out.
    private struct Known {
        let text: String
        let labels: [String]
        let takesSeveral: Bool
    }

    /// `nil` for anything that is not known to be answered truly by one of its labels.
    init?(_ input: [String: JSONValue]) {
        guard input.count == 1, let received = input["questions"], let all = received.array, (1...Self.most).contains(all.count) else { return nil }
        var questions: [Question] = [], known: [Known] = []
        for value in all {
            guard let (question, words) = Self.read(value) else { return nil }
            questions.append(question)
            known.append(words)
        }
        guard Set(known.map(\.text)).count == known.count else { return nil } // the answers go by the text
        (self.questions, self.received, self.known) = (questions, received, known)
    }

    private static func read(_ value: JSONValue) -> (Question, Known)? {
        guard let fields = value.object, fields.count == 4, let text = fields["question"]?.string, isPlain(text), let topic = fields["header"]?.string,
              let takesSeveral = fields["multiSelect"]?.bool, let all = fields["options"]?.array, all.count > 1
        else { return nil }
        var options: [Question.Option] = [], labels: [String] = []
        for value in all {
            guard let option = value.object, option.count == 2, let label = option["label"]?.string, isPlain(label), let detail = option["description"]?.string
            else { return nil }
            options.append(.init(label: Prose(label).visibleInLine, detail: Prose(detail).visible))
            labels.append(label)
        }
        // Whoever chooses has to see which one it is.
        guard Set(labels.map { Prose($0).look }).count == labels.count else { return nil }
        return (
            Question(topic: Prose(topic).visibleInLine, text: Prose(text).visibleInLine, options: options, takesSeveral: takesSeveral),
            Known(text: text, labels: labels, takesSeveral: takesSeveral)
        )
    }

    /// Claude's own dialog changes a label with a break or with a space around it, and then takes it for words of the user's.
    private static func isPlain(_ text: String) -> Bool {
        !text.isEmpty && Prose(text).hidesNothing && text.trimmingCharacters(in: .whitespacesAndNewlines) == text
    }

    func bytes(for answer: Answer) -> Data? {
        guard case .chosen(let choices) = answer, choices.questions == questions else { return nil }
        var answers: [String: JSONValue] = [:]
        for (question, places) in zip(known, choices.places) {
            guard let words = question.takesSeveral ? Self.joined(places.map { question.labels[$0] }) : question.labels[places[0]] else { return nil }
            answers[question.text] = .string(words)
        }
        return JSONValue.object(["questions": received, "answers": .object(answers)]).compact.map {
            HookAnswer.bytes(decision: #"{"behavior":"allow","updatedInput":\#($0)}"#)
        }
    }

    /// As Claude's own dialog joins them. One that could be read as two, or as quoted, is put in quotes.
    private static func joined(_ labels: [String]) -> String? {
        let items = labels.compactMap { $0.contains(where: { $0 == "," || $0 == "\"" }) ? JSONValue.string($0).compact : $0 }
        return items.count == labels.count ? items.joined(separator: ", ") : nil
    }
}
