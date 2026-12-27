import CodeHosts
import Foundation
import HostPrograms

/// GitLab, asked with one question for the requests, and for the builds by way of what the user has pushed.
public struct GitLabLogin: CodeHost {
    static let name = "GitLab"
    static let address = "gitlab.com"

    public let login = CodeLogin(host: name)
    private let program: HostProgram

    init(program: HostProgram) { self.program = program }

    public func look() async -> CodeAnswer {
        async let builds = GitLabBuilds(ask: ask).look(now: .now)
        switch await ask(["graphql", "-f", "query=" + Self.requests]) {
        case .signedOut: return .signedOut
        case .refused(let until): return .refused(until: until)
        case .declined, .silent: return .silent
        case .told(let body, _):
            guard let answer = HostJSON.decode(GitLabAnswer.self, from: body), let user = answer.data?.currentUser else { return .silent }
            do {
                return .told(user.report(builds: try await builds, isPartial: answer.errors != nil))
            } catch let refusal as GitLabBuilds.Refusal {
                return .refused(until: refusal.until)
            } catch {
                return .told(user.report(builds: nil, isPartial: true))
            }
        }
    }

    private func ask(_ arguments: [String]) async -> HostReply { await program.ask(["--hostname", Self.address] + arguments) }

    /// A reviewer stays one after the review, so only those are asked for that wait for it still.
    private static let requests = """
        query {
          currentUser {
            authoredMergeRequests(state: opened, first: 20, sort: UPDATED_DESC) { ...R }
            reviewRequestedMergeRequests(state: opened, reviewStates: [UNREVIEWED, REVIEW_STARTED], first: 20, sort: UPDATED_DESC) { ...R }
          }
        }
        fragment R on MergeRequestConnection {
          nodes {
            iid title webUrl draft conflicts detailedMergeStatus updatedAt diffHeadSha project { fullPath }
            headPipeline { status updatedAt }
            reviewers { nodes { mergeRequestInteraction { reviewState } } }
          }
        }
        """
}
