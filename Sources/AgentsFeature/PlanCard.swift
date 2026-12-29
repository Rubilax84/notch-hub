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
        CardNote("After you approve, \(face.agent) asks before each edit.").padding(.horizontal, 12)
        PlanButtons(face: face, store: store)
    }
}
