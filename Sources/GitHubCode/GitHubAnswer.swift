import CodeHosts
import Foundation
import HostPrograms

/// The answer to the question for everything. GitHub may leave out a part and tell why beside it.
struct GitHubAnswer: Decodable {
    struct Trouble: Decodable { let type: String? }

    struct Told: Decodable {
        private enum Key: CodingKey { case mine, asked, viewer }
        let mine: GitHubNodes<GitHubRequest>?
        let asked: GitHubNodes<GitHubRequest>?
        let viewer: GitHubViewer?

        init(from decoder: any Decoder) throws {
            let told = try decoder.container(keyedBy: Key.self)
            mine = try? told.decode(GitHubNodes.self, forKey: .mine)
            asked = try? told.decode(GitHubNodes.self, forKey: .asked)
            viewer = try? told.decode(GitHubViewer.self, forKey: .viewer)
        }

        /// The requests that nothing seems to be in the way of.
        var candidates: [String] { (mine?.nodes.entries ?? []).filter(\.looksReady).map(\.id) }

        /// `merges` is what GitHub said of each candidate.
        func report(isPartial: Bool, merges: [String: String]) -> CodeReport {
            CodeReport(
                mine: mine?.nodes.entries.map { $0.item(ofMine: merges[$0.id]) },
                asked: asked?.nodes.entries.map { $0.item(askedOf: viewer?.login) },
                builds: viewer?.builds,
                isPartial: isPartial || ![mine?.nodes.isWhole, asked?.nodes.isWhole, viewer?.isWhole].allSatisfy { $0 == true }
            )
        }
    }

    let data: Told?
    let errors: [Trouble]?
    /// GitHub says so with a status of 200.
    var isRefusal: Bool { errors?.contains { $0.type == "RATE_LIMITED" } ?? false }
}

struct GitHubNodes<Node: Decodable>: Decodable { let nodes: HostList<Node> }

struct GitHubViewer: Decodable {
    let login: String
    let repositoriesContributedTo: GitHubNodes<GitHubProject>

    var isWhole: Bool { repositoriesContributedTo.nodes.isWhole }
    /// Only where the last commit is the user's own: what others have broken is theirs to mend.
    var builds: [CodeItem] { repositoriesContributedTo.nodes.entries.compactMap { $0.build(of: login) } }
}

struct GitHubProject: Decodable {
    private struct Branch: Decodable {
        let name: String
        let target: GitHubCommit
    }

    let nameWithOwner: String
    /// None in an empty project.
    private let defaultBranchRef: Branch?

    /// `nil` when the last commit is somebody else's, or nothing is built.
    func build(of login: String) -> CodeItem? {
        guard let branch = defaultBranchRef, branch.target.author?.user?.login == login, let build = branch.target.build else { return nil }
        return CodeItem(
            id: .init(host: GitHubLogin.name, project: nameWithOwner, name: branch.name), title: branch.name,
            link: CodeLink(branch.target.url, on: GitHubLogin.address), commit: branch.target.oid, changed: branch.target.committedDate,
            build: build, request: nil
        )
    }
}

struct GitHubCommit: Decodable {
    struct Author: Decodable { let user: User? }
    struct User: Decodable { let login: String }
    struct Rollup: Decodable { let state: String }
    struct Suite: Decodable { let updatedAt: Date }

    let oid: String
    let committedDate: Date
    let url: String?
    let author: Author?
    let statusCheckRollup: Rollup?
    let checkSuites: GitHubNodes<Suite>?

    /// `nil` when nothing is built. Everything that checks the commit is taken together, as GitHub does.
    var build: CodeBuild? {
        guard let rollup = statusCheckRollup else { return nil }
        let state: CodeBuild.State = switch rollup.state {
        case "SUCCESS": .passed
        case "FAILURE", "ERROR": .failed
        case "PENDING", "EXPECTED": .running
        default: .unknown
        }
        // The state has no time of its own. A commit may be old and its build started again.
        // Who builds elsewhere and only reports the state has no suite: the time of that is not told.
        let moves = checkSuites?.nodes.entries.map(\.updatedAt) ?? []
        return CodeBuild(state, since: moves.reduce(committedDate, max), isCertain: !moves.isEmpty)
    }
}

/// The answer to the second question.
struct GitHubMerges: Decodable {
    private struct Merge: Decodable {
        let id: String
        let mergeStateStatus: String
    }

    private struct Told: Decodable { let nodes: HostList<Merge> }
    private let data: Told

    var states: [String: String] { Dictionary(data.nodes.entries.map { ($0.id, $0.mergeStateStatus) }) { first, _ in first } }
}
