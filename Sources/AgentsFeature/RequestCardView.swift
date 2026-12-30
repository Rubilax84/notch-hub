import Core
import HubKit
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
                Card(face: face, session: sessions.session(face.request.session), sessions: sessions, store: store, open: open)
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
    let sessions: AgentsStore
    let store: RequestStore
    let open: (Session) -> Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardTitle(face: face, session: session)
            if let explanation = face.explanation {
                CardNote(explanation).padding(.horizontal, 12)
                NoticeButtons(face: face, session: session, sessions: sessions, store: store, open: open)
            } else if let progress = store.progress {
                asked(progress)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func asked(_ progress: CardProgress) -> some View {
        switch face.request.ask {
        case .leave:
            RequestText(parts: face.parts) { store.reachedEnd(of: face.id) }
            LeaveButtons(face: face, store: store)
        case .plan(let plan): PlanCard(face: face, plan: plan, store: store)
        case .questions:
            if let sheet = progress.sheet { QuestionCard(face: face, sheet: sheet, isRead: progress.isRead, store: store) }
        }
    }
}

/// A sentence of the hub's own on a card.
struct CardNote: View {
    private let words: String
    init(_ words: String) { self.words = words }

    var body: some View {
        Text(words)
            .font(.callout)
            .foregroundStyle(.quiet)
            .fixedSize(horizontal: false, vertical: true)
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
            place
        }
    }

    /// In one row where both have room as they are, for the card is the lower the sooner it is read. The way to the folder is never cut.
    private var place: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                asker.fixedSize()
                folder.fixedSize()
            }
            VStack(alignment: .leading, spacing: 3) {
                folder
                asker
            }
        }
    }

    @ViewBuilder private var folder: some View {
        if let folder = face.folder { ExactText(folder, size: CardFace.folderSize, isQuiet: true) }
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
