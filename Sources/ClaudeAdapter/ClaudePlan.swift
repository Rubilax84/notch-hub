import Core
import Foundation
import HookRequests
import VisibleText

/// The plan of `ExitPlanMode`, and how the answers to it are written.
struct ClaudePlan: AnswerWording {
    let plan: Plan
    private let received: [String: JSONValue]

    /// `nil` without a plan, and with a field that is not known: it could allow something the card does not say.
    /// `before` is asked only for a plan that can be shown.
    init?(_ input: [String: JSONValue], before: () -> WorkMode? = { nil }) {
        guard input.count == 2, let text = input["plan"]?.string, let file = input["planFilePath"]?.string,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !file.isEmpty
        else { return nil }
        plan = Plan(text: Prose(text).visible, file: file.visibleInLine, before: before())
        received = input
    }

    func bytes(for answer: Answer) -> Data? {
        switch answer {
        // Without a mode Claude goes back to the one it had before planning, which may let edits through unasked, and nobody would have said so.
        case .approvePlan(let mode):
            JSONValue.object(received).compact.map {
                HookAnswer.bytes(decision: #"{"behavior":"allow","updatedInput":\#($0),"updatedPermissions":[{"type":"setMode","mode":"\#(Self.word(mode))","destination":"session"}]}"#)
            }
        case .keepPlanning: HookAnswer.bytes(decision: #"{"behavior":"deny","message":"The user wants to keep planning. Ask what to change."}"#)
        case .allow, .deny, .chosen: nil
        }
    }

    private static func word(_ mode: WorkMode) -> String {
        switch mode {
        case .manual: "default"
        case .auto: "auto"
        }
    }
}
