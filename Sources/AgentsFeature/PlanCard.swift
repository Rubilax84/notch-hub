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
        CardNote(plan.outlook(for: face.agent, always: store.modeAfterPlan)).padding(.horizontal, 12)
        PlanButtons(face: face, plan: plan, store: store)
    }
}

extension WorkMode {
    /// As Claude calls it.
    var name: String {
        switch self {
        case .manual: "Manual"
        case .auto: "Auto"
        }
    }
}

extension Plan {
    /// What each of the buttons means, and how it was before. With `always` there is only one.
    func outlook(for agent: String, always mode: WorkMode? = nil) -> String {
        switch mode {
        case .manual: return "After you approve, \(agent) asks before each edit."
        case .auto: return "After you approve, \(agent) goes on by itself."
        case nil: break
        }
        let choice = "In Manual \(agent) asks before each edit, in Auto it goes on by itself."
        return before.map { "Before the plan it worked in \($0.name). " + choice } ?? choice
    }
}
