import CodeHosts
import Foundation
import HostPrograms

/// A pull request as the question asks for it.
struct GitHubRequest: Decodable {
    private struct Project: Decodable { let nameWithOwner: String }
    private struct Change: Decodable { let commit: GitHubCommit }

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

    private var commit: GitHubCommit? { commits.nodes.entries.first?.commit }
    /// A commit that was not understood is not one that nothing checks.
    private var build: CodeBuild? { commit.map(\.build) ?? CodeBuild(.unknown, since: updatedAt) }

    /// Nothing that was told is in its way. There may be more: a branch that is behind, a talk that is not settled.
    var looksReady: Bool {
        !isDraft && mergeable == "MERGEABLE" && [nil, "APPROVED"].contains(reviewDecision) && [nil, .passed].contains(build?.state(at: .now))
    }

    func item(_ role: CodeRequest.Role, merge: String?) -> CodeItem {
        CodeItem(
            id: .init(host: GitHubLogin.name, project: repository.nameWithOwner, name: "#\(number)"), title: title,
            link: CodeLink(url, on: GitHubLogin.address), commit: commit?.oid ?? "", changed: updatedAt, build: build,
            request: CodeRequest(role: role, isDraft: isDraft, standing: standing(merge))
        )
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
