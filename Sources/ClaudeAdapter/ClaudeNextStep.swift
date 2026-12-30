import Core
import Foundation
import HookRequests
import VisibleText

extension NextStep {
    /// What the hook has left of the Claude app's question at the end of a turn (`Sources/ClaudeHook/NextStepWord.swift`). `nil` for anything else.
    /// It is only shown, and never answered from here.
    public init?(claude message: Data, at moment: Date = .now) {
        guard let fields = JSONValue(parsing: message)?.object, let session = fields["asked_in"]?.string, let question = fields["question"]?.string else { return nil }
        let words = Prose(BareWords(question).text).visibleInLine // as those of any question: without emoji around them, and nothing hidden
        guard !words.isEmpty else { return nil }
        self.init(session: SessionID(source: .claude, value: session), moment: moment, question: words)
    }
}
