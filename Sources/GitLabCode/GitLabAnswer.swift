import CodeHosts
import Foundation
import HostPrograms

/// The answer to the question for the requests.
struct GitLabAnswer: Decodable {
    struct Trouble: Decodable {}
    struct Told: Decodable {
        private enum Key: CodingKey { case currentUser }
        let user: GitLabUser?
        /// It has answered, and to nobody. That is not the same as to say nothing of the user.
        let isToNobody: Bool

        init(from decoder: any Decoder) throws {
            let told = try decoder.container(keyedBy: Key.self)
            isToNobody = told.contains(.currentUser) ? try told.decodeNil(forKey: .currentUser) : false
            user = try told.decodeIfPresent(GitLabUser.self, forKey: .currentUser)
        }
    }

    let data: Told?
    let errors: [Trouble]?
}

struct GitLabNodes<Node: Decodable>: Decodable { let nodes: HostList<Node> }

struct GitLabUser: Decodable {
    private enum Key: CodingKey { case authoredMergeRequests, reviewRequestedMergeRequests }
    private let mine: GitLabNodes<GitLabRequest>?
    private let asked: GitLabNodes<GitLabRequest>?

    init(from decoder: any Decoder) throws {
        let user = try decoder.container(keyedBy: Key.self)
        mine = try? user.decode(GitLabNodes.self, forKey: .authoredMergeRequests)
        asked = try? user.decode(GitLabNodes.self, forKey: .reviewRequestedMergeRequests)
    }

    func report(builds: [CodeItem]?, isPartial: Bool) -> CodeReport {
        CodeReport(
            mine: mine?.nodes.entries.map { $0.item(.author) }, asked: asked?.nodes.entries.map { $0.item(.reviewer) }, builds: builds,
            isPartial: isPartial || mine?.nodes.isWhole == false || asked?.nodes.isWhole == false
        )
    }
}

/// A merge request as the question asks for it.
struct GitLabRequest: Decodable {
    struct Project: Decodable { let fullPath: String }
    struct Pipeline: Decodable {
        let status: String
        let updatedAt: Date
    }
    struct Reviewer: Decodable { let mergeRequestInteraction: Interaction? }
    struct Interaction: Decodable { let reviewState: String? }

    let iid: String
    let title: String
    let webUrl: String?
    let draft: Bool
    let conflicts: Bool
    let detailedMergeStatus: String?
    let updatedAt: Date
    let diffHeadSha: String?
    let project: Project
    let headPipeline: Pipeline?
    let reviewers: GitLabNodes<Reviewer>?

    func item(_ role: CodeRequest.Role) -> CodeItem {
        CodeItem(
            id: .init(host: GitLabLogin.name, project: project.fullPath, name: "!" + iid), title: title,
            link: CodeLink(webUrl, on: GitLabLogin.address), commit: diffHeadSha ?? "", changed: updatedAt,
            build: headPipeline.map { CodeBuild(CodeBuild.State(gitLab: $0.status), since: $0.updatedAt) },
            request: CodeRequest(role: role, isDraft: draft, standing: standing, asksForChanges: asksForChanges, knowsConflict: conflicts || told != .unknown)
        )
    }

    // GitLab names one hindrance at a time, and these two are not always the one.
    private var standing: CodeRequest.Standing { conflicts ? .conflict : asksForChanges ? .changesRequested : told }

    private var asksForChanges: Bool { reviewers?.nodes.entries.contains { $0.mergeRequestInteraction?.reviewState == "REQUESTED_CHANGES" } == true }

    /// The one that it names.
    private var told: CodeRequest.Standing {
        switch detailedMergeStatus {
        case "MERGEABLE": .ready
        case "CONFLICT": .conflict
        case "REQUESTED_CHANGES": .changesRequested
        case "NOT_APPROVED": .inReview
        case "BLOCKED_STATUS", "CI_MUST_PASS", "CI_STILL_RUNNING", "COMMITS_STATUS", "DISCUSSIONS_NOT_RESOLVED", "DRAFT_STATUS",
             "EXTERNAL_STATUS_CHECKS", "JIRA_ASSOCIATION", "LOCKED_LFS_FILES", "LOCKED_PATHS", "MERGE_TIME", "MISSING_LINKED_WORK_ITEM",
             "NEED_REBASE", "SECURITY_POLICIES_VIOLATIONS", "SECURITY_POLICY_PIPELINE_CHECK", "TITLE_NOT_MATCHING": .open
        default: .unknown // it is still looking, or this is a word we do not know
        }
    }
}

extension CodeBuild.State {
    /// GitLab's word for how a pipeline is, written large or small.
    init(gitLab status: String) {
        self = switch status.uppercased() {
        case "SUCCESS": .passed
        case "FAILED": .failed
        case "CREATED", "WAITING_FOR_RESOURCE", "PREPARING", "WAITING_FOR_CALLBACK", "PENDING", "RUNNING", "CANCELING": .running
        case "CANCELED", "SCHEDULED": .stopped
        case "SKIPPED": .skipped
        case "MANUAL": .manual
        default: .unknown
        }
    }
}
