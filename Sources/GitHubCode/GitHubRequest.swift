import CodeHosts
import Foundation
import HostPrograms

/// A pull request as the question asks for it.
struct GitHubRequest: Decodable {
    private struct Project: Decodable { let nameWithOwner: String }
    private struct Change: Decodable { let commit: GitHubCommit }
    private struct Review: Decodable {
        let state: String
        let submittedAt: Date?
    }
    private struct Asking: Decodable {
        struct Reviewer: Decodable {
            let __typename: String
            /// Only of a person.
            let login: String?
        }
        let createdAt: Date
        /// `nil` for one that this login may not see.
        let requestedReviewer: Reviewer?
        var isOfTeam: Bool { requestedReviewer.map { $0.__typename == "Team" } ?? true }
    }

    let id: String
    private let number: Int
    private let title: String
    private let url: String
    private let isDraft: Bool
    private let mergeable: String
    private let reviewDecision: String?
    private let updatedAt: Date
    private let repository: Project
    private let commits: GitHubNodes<Change>
    /// The last word of each reviewer. Asked for only of the user's own.
    private let latestOpinionatedReviews: GitHubNodes<Review>?
    /// Whose review was asked, and when. Asked for only of others'.
    private let timelineItems: GitHubNodes<Asking>?

    private var commit: GitHubCommit? { commits.nodes.entries.first?.commit }
    /// A commit that was not understood is not one that nothing checks.
    private var build: CodeBuild? { commit.map(\.build) ?? CodeBuild(.unknown, since: updatedAt) }

    /// Nothing that was told is in its way. There may be more: a branch that is behind, a talk that is not settled.
    var looksReady: Bool {
        !isDraft && mergeable == "MERGEABLE" && [nil, "APPROVED"].contains(reviewDecision) && [nil, .passed].contains(build?.state(at: .now))
    }

    /// `merge` is what GitHub says of taking it in.
    func item(ofMine merge: String?) -> CodeItem {
        let asksForChanges = reviewDecision == "CHANGES_REQUESTED"
        return item(CodeRequest(
            role: .author, isDraft: isDraft, standing: standing(merge), asksForChanges: asksForChanges,
            knowsConflict: ["MERGEABLE", "CONFLICTING"].contains(mergeable), since: asksForChanges ? changesRequested : nil
        ))
    }

    func item(askedOf login: String?) -> CodeItem {
        item(CodeRequest(role: .reviewer, isDraft: isDraft, standing: standing(nil), since: asked(login)))
    }

    private func item(_ request: CodeRequest) -> CodeItem {
        CodeItem(
            id: .init(host: GitHubLogin.name, project: repository.nameWithOwner, name: "#\(number)"), title: title,
            link: CodeLink(url, on: GitHubLogin.address), commit: commit?.oid ?? "", changed: updatedAt, build: build,
            request: request
        )
    }

    /// When somebody last did so.
    private var changesRequested: Date? {
        latestOpinionatedReviews?.nodes.entries.filter { $0.state == "CHANGES_REQUESTED" }.compactMap(\.submittedAt).max()
    }

    /// When the user was last asked, or else their team: but of several teams it is not known which one is theirs.
    private func asked(_ login: String?) -> Date? {
        let all = timelineItems?.nodes.entries ?? []
        let own = login.map { login in all.filter { $0.requestedReviewer?.login == login } } ?? []
        let teams = all.filter(\.isOfTeam)
        return own.map(\.createdAt).max() ?? (teams.count == 1 && login != nil ? teams[0].createdAt : nil)
    }

    private func standing(_ merge: String?) -> CodeRequest.Standing {
        if mergeable == "CONFLICTING" { return .conflict }
        if reviewDecision == "CHANGES_REQUESTED" { return .changesRequested }
        if reviewDecision == "REVIEW_REQUIRED" { return .inReview }
        guard mergeable == "MERGEABLE", [nil, "APPROVED"].contains(reviewDecision) else { return .unknown }
        guard looksReady else { return .open }
        return switch merge {
        case "CLEAN", "HAS_HOOKS": .ready
        case "BLOCKED", "BEHIND", "UNSTABLE", "DRAFT": .open
        case "DIRTY": .conflict
        default: .unknown
        }
    }
}
