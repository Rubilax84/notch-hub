import CodeHosts
import Foundation
import HostPrograms

/// One of the user's own pushes, as `events` tells it.
struct GitLabPush: Decodable {
    struct Data: Decodable {
        let ref_type: String
        let ref: String?
        /// `nil` when the branch was removed.
        let commit_to: String?
    }

    let project_id: Int
    let push_data: Data

    /// And not of a tag.
    var isOfBranch: Bool { push_data.ref_type == "branch" }
}

struct GitLabProjects: Decodable {
    struct Told: Decodable { let projects: GitLabNodes<GitLabProject> }
    let data: Told
}

struct GitLabProject: Decodable {
    struct Repository: Decodable { let rootRef: String? }
    let id: String
    let fullPath: String
    private let repository: Repository?

    /// `gid://gitlab/Project/12` is 12.
    var number: Int? { id.split(separator: "/").last.flatMap { Int($0) } }
    var mainBranch: String? { repository?.rootRef }
}

struct GitLabPipeline: Decodable {
    let sha: String
    let status: String
    let updated_at: Date
    let web_url: String?

    func item(of project: String, branch: String) -> CodeItem {
        CodeItem(
            id: .init(host: GitLabLogin.name, project: project, name: branch), title: branch, link: CodeLink(web_url, on: GitLabLogin.address),
            commit: sha, changed: updated_at, build: CodeBuild(CodeBuild.State(gitLab: status), since: updated_at), request: nil
        )
    }
}
