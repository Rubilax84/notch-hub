import Core
import HubKit
import HubStyle
import SwiftUI

/// The row below what is asked: always the way out and the time that is left, then what this kind of request can be told.
struct AnswerRow<Answers: View>: View {
    let face: CardFace
    let store: RequestStore
    @ViewBuilder let answers: () -> Answers

    var body: some View {
        HStack(spacing: 8) {
            CardButton("Leave to \(face.agent)", .leave, on: face.id, store)
                .accessibilityHint("Takes this card away. \(face.asker) asks in its own window.")
            TimeLeft(deadline: face.deadline)
            Spacer(minLength: 0)
            answers()
        }
        .disabled(!face.isAnswerable)
    }
}

struct LeaveButtons: View {
    let face: CardFace
    let store: RequestStore

    var body: some View {
        AnswerRow(face: face, store: store) {
            CardButton("Deny", .deny, on: face.id, store)
            CardButton("Allow", .allow, on: face.id, store)
                .disabled(!store.isRead)
                .accessibilityHint(store.isRead ? "" : "Read the request to its end first")
        }
    }
}

struct PlanButtons: View {
    let face: CardFace
    let plan: Plan
    let store: RequestStore

    var body: some View {
        if case .always(let mode) = store.afterPlan {
            AnswerRow(face: face, store: store) {
                keepPlanning
                approve("Approve Plan", mode) // how it goes on stands above: there is no room for it here
            }
        } else {
            // All in one row there is no room for.
            VStack(alignment: .trailing, spacing: 10) {
                AnswerRow(face: face, store: store) { keepPlanning }
                HStack(spacing: 8) { ForEach(store.afterPlan.choices(for: plan), id: \.self) { approve("Approve in \($0.name)", $0, isProminent: $0 == plan.before) } }.disabled(!face.isAnswerable)
            }
        }
    }

    private var keepPlanning: some View { CardButton("Keep Planning", .keepPlanning, on: face.id, store) }

    private func approve(_ title: String, _ mode: WorkMode, isProminent: Bool = false) -> some View {
        CardButton(title, .approvePlan(mode), on: face.id, store, isProminent: isProminent)
            .disabled(!store.isRead)
            .accessibilityHint(store.isRead ? "" : "Read the plan to its end first")
    }
}

struct NoticeButtons: View {
    let face: CardFace
    let session: Session?
    let sessions: AgentsStore
    let store: RequestStore
    let open: (Session) -> Bool

    var body: some View {
        HStack(spacing: 8) {
            if let session, sessions.missed?.id == session.id { Text("It has no window to open.").font(.subheadline).foregroundStyle(.quiet).padding(.leading, 6) }
            Spacer()
            CardButton("Dismiss", .leave, on: face.id, store)
            if let session, sessions.hasWindow(session) { CardButton("Open Session", .open { open(session) }, on: face.id, store) }
        }
    }
}

/// A system button whose click counts only when the mouse went down on the same card.
struct CardButton: View {
    let title: String
    let action: CardAction
    let id: RequestID
    let store: RequestStore
    let isProminent: Bool

    /// `isProminent` for the one that is likely meant.
    init(_ title: String, _ action: CardAction, on id: RequestID, _ store: RequestStore, isProminent: Bool = false) {
        self.title = title
        self.action = action
        self.id = id
        self.store = store
        self.isProminent = isProminent
    }

    var body: some View {
        GuardedButton(title, isProminent: isProminent) { store.pressed(on: id) } pressEnded: { store.pressEnded() } click: { store.click(action, on: id) }
    }
}
