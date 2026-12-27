import CodeHosts
import Foundation
import HostPrograms

/// GitHub, asked for one login with one question for everything, and a second one where something looks ready.
public struct GitHubLogin: CodeHost {
    static let name = "GitHub"
    static let address = "github.com"

    public let login: CodeLogin
    private let program: HostProgram

    init(profile: String?, program: HostProgram) {
        login = CodeLogin(host: Self.name, profile: profile)
        self.program = program
    }

    public func look() async -> CodeAnswer {
        switch await ask(Self.everything) {
        case .signedOut: return .signedOut
        case .refused(let until): return .refused(until: until)
        case .declined, .silent: return .silent
        case .told(let body, let opens):
            guard let answer = HostJSON.decode(GitHubAnswer.self, from: body) else { return .silent }
            if answer.isRefusal { return .refused(until: opens) }
            guard let data = answer.data else { return .silent }
            let (merges, refusal) = await merges(data.candidates)
            var report = data.report(isPartial: answer.errors != nil || merges == nil, merges: merges ?? [:])
            report.refusal = refusal
            return .told(report)
        }
    }

    /// What GitHub itself says of taking each in. To ask it of all took GitHub 2 to 6 s more, so only those are asked for that have no other hindrance.
    /// `nil` when it does not say.
    private func merges(_ ids: [String]) async -> (states: [String: String]?, refusal: CodeRefusal?) {
        guard !ids.isEmpty else { return ([:], nil) }
        return switch await ask(Self.merging, ids.flatMap { ["-f", "ids[]=" + $0] }) {
        case .told(let body, _): (HostJSON.decode(GitHubMerges.self, from: body)?.states, nil)
        case .refused(let until): (nil, CodeRefusal(until: until))
        case .signedOut, .declined, .silent: (nil, nil)
        }
    }

    private func ask(_ query: String, _ variables: [String] = []) async -> HostReply {
        await program.ask(["--hostname", Self.address, "graphql", "-f", "query=" + query] + variables)
    }

    private static let everything = """
        query {
          mine: search(query: "is:pr is:open author:@me archived:false sort:updated", type: ISSUE, first: 20) { nodes { ...R ...Reviews } }
          asked: search(query: "is:pr is:open review-requested:@me archived:false sort:updated", type: ISSUE, first: 20) { nodes { ...R ...Asked } }
          viewer {
            login
            repositoriesContributedTo(
              first: 10, contributionTypes: [COMMIT], includeUserRepositories: true, orderBy: {field: PUSHED_AT, direction: DESC}
            ) { nodes { nameWithOwner defaultBranchRef { name target { ... on Commit { url author { user { login } } ...C } } } } }
          }
        }
        fragment R on PullRequest {
          id number title url isDraft mergeable reviewDecision updatedAt repository { nameWithOwner }
          commits(last: 1) { nodes { commit { ...C } } }
        }
        fragment Reviews on PullRequest { latestOpinionatedReviews(first: 10) { nodes { state submittedAt } } }
        fragment Asked on PullRequest {
          timelineItems(last: 20, itemTypes: [REVIEW_REQUESTED_EVENT]) {
            nodes { ... on ReviewRequestedEvent { createdAt requestedReviewer { __typename ... on User { login } } } }
          }
        }
        fragment C on Commit { oid committedDate statusCheckRollup { state } checkSuites(last: 5) { nodes { updatedAt } } }
        """

    private static let merging = "query($ids: [ID!]!) { nodes(ids: $ids) { ... on PullRequest { id mergeStateStatus } } }"
}
