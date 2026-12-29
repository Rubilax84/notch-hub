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
    let store: RequestStore

    var body: some View {
        AnswerRow(face: face, store: store) {
            CardButton("Keep Planning", .keepPlanning, on: face.id, store)
            CardButton("Approve Plan", .approvePlan, on: face.id, store)
                .disabled(!store.isRead)
                .accessibilityHint(store.isRead ? "" : "Read the plan to its end first")
        }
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

/// Changes once a second, and only while it is on the screen.
struct TimeLeft: View {
    let deadline: ContinuousClock.Instant?

    var body: some View {
        if let deadline {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let seconds = Self.seconds(until: deadline, from: .now)
                Text("\(seconds) s")
                    .monospacedDigit()
                    .accessibilityLabel("\(seconds) seconds left")
            }
            .font(.subheadline)
            .foregroundStyle(.quiet)
            .fixedSize()
        }
    }

    nonisolated static func seconds(until deadline: ContinuousClock.Instant, from now: ContinuousClock.Instant) -> Int {
        max(0, Int((now.duration(to: deadline) / .seconds(1)).rounded(.up)))
    }
}

/// A system button whose click counts only when the mouse went down on the same card.
struct CardButton: View {
    let title: String
    let action: CardAction
    let id: RequestID
    let store: RequestStore

    init(_ title: String, _ action: CardAction, on id: RequestID, _ store: RequestStore) {
        self.title = title
        self.action = action
        self.id = id
        self.store = store
    }

    var body: some View {
        GuardedButton(title) { store.pressed(on: id) } pressEnded: { store.pressEnded() } click: { store.click(action, on: id) }
    }
}
