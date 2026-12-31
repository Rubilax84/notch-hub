import Core
import SwiftUI

/// What the agent is going to do, to be read before a yes.
struct PlanCard: View {
    let face: CardFace
    let plan: Plan
    let store: RequestStore

    var body: some View {
        ReadingBox(heightLimit: RequestText.heightLimit, hint: "The plan can be approved when its end has been shown.") {
            store.reachedEnd(of: face.id)
        } content: {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(face.parts.indices, id: \.self) { PartView(part: face.parts[$0]) }
                PlanText(text: plan.text)
                // The agent goes by what is in there at that moment, which may no longer be this.
                ProseText("Kept in \(plan.file)", size: 11.5, isQuiet: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
        CardNote(plan.outlook(for: face.agent, by: store.afterPlan)).padding(.horizontal, 12)
        PlanButtons(face: face, plan: plan, store: store)
    }
}

extension WorkMode {
    /// As Claude calls it.
    var name: String {
        switch self {
        case .manual: "Manual"
        case .auto: "Auto"
        case .acceptEdits: "Accept Edits"
        }
    }

    /// What it means, after the name of the agent.
    fileprivate var meaning: String {
        switch self {
        case .manual: "asks before each edit"
        case .auto: "goes on by itself"
        case .acceptEdits: "edits files by itself and asks before most else"
        }
    }
}

extension Plan {
    /// What each of the buttons means, and how it was before.
    func outlook(for agent: String, by rule: PlanRule = .asked) -> String {
        switch (rule, before) {
        case (.always(let mode), _): return "After you approve, \(agent) \(mode.meaning)."
        case (.asBefore, let mode?): return "After you approve, \(agent) \(mode.meaning), as before the plan."
        case (.asked, _), (.asBefore, nil): break
        }
        let choice = "In Manual \(agent) asks before each edit, in Auto it goes on by itself."
        return before.map { "Before the plan it worked in \($0.name). " + choice } ?? choice
    }
}
