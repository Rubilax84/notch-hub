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
            guard let answer = HostJSON.decode(GitLabAnswer.self, from: body), let data = answer.data else { return .silent }
            // Without a login it answers all the same, with a status of 200.
            if data.isToNobody, answer.errors == nil { return .signedOut }
            guard let user = data.user else { return .silent }
            // The requests are told also without the builds.
            var told: [CodeItem]?, refusal: CodeRefusal?
            do { told = try await builds } catch { refusal = (error as? GitLabBuilds.Refusal).map { CodeRefusal(until: $0.until) } }
            var report = user.report(builds: told, isPartial: answer.errors != nil)
            report.refusal = refusal
            return .told(report)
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
