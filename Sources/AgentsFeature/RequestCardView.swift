import Core
import HubStyle
import NotchShell
import SwiftUI

/// The front card, one after the other.
public struct RequestCardView: View {
    private let store: RequestStore
    private let sessions: AgentsStore
    private let open: (Session) -> Bool
    @Environment(\.displayPlace) private var place

    /// `open` tells whether it could show the session.
    public init(store: RequestStore, sessions: AgentsStore, open: @escaping (Session) -> Bool) {
        self.store = store
        self.sessions = sessions
        self.open = open
    }

    public var body: some View {
        ZStack(alignment: .top) {
            if let face = store.front {
                Card(face: face, session: sessions.session(face.request.session), store: store, open: open)
                    .id(face.id)
                    .transition(Motion.swap)
            }
        }
        .onChange(of: place, initial: true) { store.moved() }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { _ in store.moved() }
        .accessibilityElement(children: .contain)
    }
}

private struct Card: View {
    let face: CardFace
    let session: Session?
    let store: RequestStore
    let open: (Session) -> Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(face: face, session: session)
            if let explanation = face.explanation {
                Text(explanation)
                    .font(.callout)
                    .foregroundStyle(.quiet)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 6)
                noticeButtons
            } else {
                RequestText(parts: face.parts) { store.reachedEnd(of: face.id) }
                requestButtons
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var noticeButtons: some View {
        HStack(spacing: 8) {
            Spacer()
            CardButton("Dismiss", .leave, on: face.id, store)
            if let session { CardButton("Open Session", .open { open(session) }, on: face.id, store) }
        }
    }

    private var requestButtons: some View {
        HStack(spacing: 8) {
            CardButton("Leave to \(face.agent)", .leave, on: face.id, store)
                .accessibilityHint("Takes this card away. \(face.agent) asks in its own window.")
            TimeLeft(deadline: deadline)
            Spacer(minLength: 0)
            CardButton("Deny", .deny, on: face.id, store)
            CardButton("Allow", .allow, on: face.id, store)
                .disabled(!store.isRead)
                .accessibilityHint(store.isRead ? "" : "Read the request to its end first")
        }
        .disabled(isSending)
    }

    private var isSending: Bool { if case .sending = face.kind { true } else { false } }

    private var deadline: ContinuousClock.Instant? {
        switch face.kind {
        case .request(let deadline), .sending(let deadline): deadline
        case .notice, .unconfirmed: nil
        }
    }
}

/// Who asks, and for what, on a tile like that of a session that waits.
private struct CardTitle: View {
    let face: CardFace
    let session: Session?

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            Badge(face.look.symbol, face.look.plate, size: 34)
            words
        }
        .padding(12)
        .onTile(face.look.tint)
        .accessibilityElement(children: .combine)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 3) {
            WholeText(face.title)
                .font(.system(size: 14, weight: .semibold))
            if let folder = face.folder { ExactText(folder, size: CardFace.folderSize, isQuiet: true) }
            asker
        }
    }

    /// Whose request it is: the session, its login and its helper, as far as they are worth a word.
    @ViewBuilder private var asker: some View {
        if name != nil || face.request.profile != nil || face.request.agentID != nil {
            HStack(spacing: 10) {
                if let name { Text(verbatim: name) }
                if let profile = face.request.profile {
                    Label { Text(verbatim: profile).truncationMode(.middle) } icon: { Image(systemName: "person.crop.circle") }
                        .accessibilityLabel("Profile \(profile)")
                }
                if let helper = face.request.agentID {
                    Label("Subagent", systemImage: "arrow.triangle.branch").help(helper).fixedSize()
                }
            }
            .labelStyle(TagStyle())
            .font(.system(size: 11.5))
            .foregroundStyle(.quiet)
            .lineLimit(1)
        }
    }

    /// Of the session, where it says more than the folder.
    private var name: String? { session.flatMap { $0.name == $0.project ? nil : $0.name } }
}

private struct TagStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.imageScale(.small)
            configuration.title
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
private struct CardButton: View {
    let title: String
    let action: CardAction
    let id: RequestID
    let store: RequestStore
    @GestureState private var isDown = false

    init(_ title: String, _ action: CardAction, on id: RequestID, _ store: RequestStore) {
        self.title = title
        self.action = action
        self.id = id
        self.store = store
    }

    var body: some View {
        Button(title) { store.click(action, on: id) }
            .buttonStyle(.glass)
            .controlSize(.large)
            .fixedSize()
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .updating($isDown) { _, isDown, _ in
                        if !isDown { store.pressed(on: id) }
                        isDown = true
                    }
                    // After the button has had its turn.
                    .onEnded { _ in Task { store.pressEnded() } }
            )
    }
}
