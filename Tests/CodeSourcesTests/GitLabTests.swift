@testable import CodeHosts
import Foundation
@testable import GitLabCode
import Testing
import TestSupport

@Suite(.timeLimit(.minutes(1)))
struct GitLabTests {
    private let hosts: FakeHosts
    init() throws {
        hosts = try FakeHosts()
        try hosts.write("Library/Application Support/glab-cli/config.yml", "")
    }

    private static func request(
        _ number: Int = 12, build: String? = "SUCCESS", status: String? = "MERGEABLE", conflicts: Bool = false, review: String? = "UNREVIEWED", isDraft: Bool = false
    ) -> String {
        """
        {"iid":"\(number)","title":"Paint the rocket","webUrl":"https://gitlab.com/acme/rocket/-/merge_requests/\(number)","draft":\(isDraft),"conflicts":\(conflicts),
        "detailedMergeStatus":\(status.map { "\"\($0)\"" } ?? "null"),"updatedAt":"2026-12-27T17:12:00Z","diffHeadSha":"c1","project":{"fullPath":"acme/rocket"},
        "headPipeline":\(build.map { #"{"status":"\#($0)","updatedAt":"2026-12-27T17:10:00Z"}"# } ?? "null"),
        "reviewers":{"nodes":[{"mergeRequestInteraction":null},{"mergeRequestInteraction":{"reviewState":\(review.map { "\"\($0)\"" } ?? "null")}}]}}
        """
    }

    private static func user(mine: [String] = [], asked: [String] = [], more: String = "") -> String {
        #"{"data":{"currentUser":{"authoredMergeRequests":{"nodes":[\#(mine.joined(separator: ","))]},"reviewRequestedMergeRequests":{"nodes":[\#(asked.joined(separator: ","))]}}}\#(more)}"#
    }

    private static func push(_ project: Int, _ branch: String = "main", _ commit: String? = "b1", type: String = "branch") -> String {
        #"{"project_id":\#(project),"push_data":{"ref_type":"\#(type)","ref":"\#(branch)","commit_to":\#(commit.map { "\"\($0)\"" } ?? "null")}}"#
    }

    private static func projects(_ list: (Int, String?)...) -> String {
        let nodes = list.map { #"{"id":"gid://gitlab/Project/\#($0.0)","fullPath":"acme/p\#($0.0)","repository":\#($0.1.map { #"{"rootRef":"\#($0)"}"# } ?? "null")}"# }
        return #"{"data":{"projects":{"nodes":[\#(nodes.joined(separator: ","))]}}}"#
    }

    private static func pipeline(_ status: String = "failed", sha: String = "b1", link: String = "https://gitlab.com/acme/p1/-/pipelines/5") -> String {
        #"[{"sha":"\#(sha)","status":"\#(status)","updated_at":"2026-12-27T17:10:00.250Z","web_url":"\#(link)"}]"#
    }

    private static let nothing = reply("[]")

    private func look(_ user: String, events: String = nothing, projects: String = nothing, pipelines: [(String, String)] = []) async throws -> CodeAnswer {
        try hosts.program("glab", answers: [("currentUser", user), ("events?", events), ("projects(ids", projects)] + pipelines)
        return await (try #require(GitLabLogins(programs: hosts.programs, limit: .seconds(20)).all().first)).look()
    }

    private func mine(_ request: String) async throws -> CodeItem? { try await look(reply(Self.user(mine: [request]))).report?.mine?.first }

    @Test func tellsTheRequests() async throws {
        let report = try #require(try await look(reply(Self.user(mine: [Self.request(build: "FAILED", status: "CI_MUST_PASS")], asked: [Self.request(13)]))).report)
        #expect(!report.isPartial && report.builds == [])
        #expect(report.mine == [CodeItem(
            id: .init(host: "GitLab", project: "acme/rocket", name: "!12"), title: "Paint the rocket", link: CodeLink("https://gitlab.com/acme/rocket/-/merge_requests/12", on: "gitlab.com"),
            commit: "c1", changed: at("2026-12-27T17:12:00Z"), build: CodeBuild(.failed, since: at("2026-12-27T17:10:00Z")), request: CodeRequest(role: .author, isDraft: false, standing: .open)
        )])
        #expect(report.asked?.map(\.id.name) == ["!13"] && report.asked?.first?.request?.role == .reviewer)
        #expect(hosts.asked.count == 2 && hosts.asked.allSatisfy { $0.hasPrefix("api --include --hostname gitlab.com ") })
        #expect(try await mine(Self.request(isDraft: true))?.request?.isDraft == true)
    }

    @Test(arguments: [
        ("SUCCESS", CodeBuild.State.passed), ("FAILED", .failed), ("CREATED", .running), ("WAITING_FOR_RESOURCE", .running), ("PREPARING", .running), ("WAITING_FOR_CALLBACK", .running),
        ("PENDING", .running), ("RUNNING", .running), ("CANCELING", .running), ("CANCELED", .stopped), ("SKIPPED", .skipped), ("MANUAL", .manual), ("SCHEDULED", .stopped),
        ("SOMETHING_NEW", .unknown), ("running", .running),
    ])
    func eachStateOfABuild(said: String, state: CodeBuild.State) { #expect(CodeBuild.State(gitLab: said) == state) }

    @Test func eachStandingOfARequest() async throws {
        #expect(try await mine(Self.request(build: nil))?.build == nil)
        for (request, standing) in [
            (Self.request(), CodeRequest.Standing.ready), (Self.request(conflicts: true), .conflict), (Self.request(review: "REQUESTED_CHANGES"), .changesRequested), (Self.request(review: nil), .ready),
            (Self.request(status: "CONFLICT"), .conflict), (Self.request(status: "REQUESTED_CHANGES"), .changesRequested),
            (Self.request(status: "NOT_APPROVED"), .inReview), (Self.request(status: "CHECKING"), .unknown), (Self.request(status: "UNCHECKED"), .unknown), (Self.request(status: "SOMETHING_NEW"), .unknown), (Self.request(status: nil), .unknown),
        ] { #expect(try await mine(request)?.request?.standing == standing, "\(request)") }
        for status in [
            "BLOCKED_STATUS", "CI_MUST_PASS", "CI_STILL_RUNNING", "COMMITS_STATUS", "DISCUSSIONS_NOT_RESOLVED", "DRAFT_STATUS", "EXTERNAL_STATUS_CHECKS", "JIRA_ASSOCIATION", "LOCKED_LFS_FILES",
            "LOCKED_PATHS", "MERGE_TIME", "MISSING_LINKED_WORK_ITEM", "NEED_REBASE", "SECURITY_POLICIES_VIOLATIONS", "SECURITY_POLICY_PIPELINE_CHECK", "TITLE_NOT_MATCHING",
        ] { #expect(try JSONDecoder.request(Self.request(status: status)).item(.author).request?.standing == .open, "\(status)") }
    }

    @Test func aConflictTakesNothingAwayFromAReview() async throws {
        for (request, asks, knows) in [
            (Self.request(conflicts: true, review: "REQUESTED_CHANGES"), true, true), (Self.request(status: "CHECKING", review: "REQUESTED_CHANGES"), true, false), (Self.request(), false, true),
            (Self.request(status: "CHECKING"), false, false), (Self.request(status: "CHECKING", conflicts: true), false, true), (Self.request(status: "REQUESTED_CHANGES"), true, true),
        ] {
            let read = try #require(try await mine(request)?.request)
            #expect(read.asksForChanges == asks && read.knowsConflict == knows, "\(request)")
        }
    }

    @Test func tellsTheLastBuildOfEachMainBranchThatWasPushedTo() async throws {
        let events = [Self.push(1), Self.push(1, "main", "b0"), Self.push(2, "trunk/1"), Self.push(3, "feature"), Self.push(4), Self.push(5, "main", nil), Self.push(6, "v1", type: "tag"), Self.push(7)]
        let report = try #require(try await look(
            reply(Self.user()), events: reply("[\(events.joined(separator: ","))]"),
            projects: reply(Self.projects((7, "main"), (5, "main"), (1, "main"), (2, "trunk/1"), (3, "main"), (4, nil))),
            pipelines: [("projects/1/pipelines?ref=main&per_page=1", reply(Self.pipeline())), ("projects/2/pipelines?ref=trunk%2F1", reply(Self.pipeline(sha: "somebody's"))), ("projects/7/", reply("[]"))]
        ).report)
        #expect(report.builds == [CodeItem(
            id: .init(host: "GitLab", project: "acme/p1", name: "main"), title: "main", link: CodeLink("https://gitlab.com/acme/p1/-/pipelines/5", on: "gitlab.com"),
            commit: "b1", changed: at("2026-12-27T17:10:00Z") + 0.25, build: CodeBuild(.failed, since: at("2026-12-27T17:10:00Z") + 0.25), request: nil
        )], "not of a branch of its own, a removed one, a tag, or somebody else's commit")
        #expect(!report.isPartial && hosts.asked.count { $0.contains("/pipelines?") } == 3)
        let day = (Date.now - 8 * 24 * 60 * 60).formatted(.iso8601.year().month().day())
        #expect(hosts.asked.contains { $0.contains("events?action=pushed&per_page=100&after=\(day) ") })
        #expect(hosts.asked.contains { $0.contains(#"ids: ["gid://gitlab/Project/1", "gid://gitlab/Project/2", "gid://gitlab/Project/3", "gid://gitlab/Project/4", "gid://gitlab/Project/5", "gid://gitlab/Project/7"]"#) })
    }

    @Test func asksAboutFiveProjectsAtMostTheLastPushedTo() async throws {
        let numbers = Array(11...35)
        let events = numbers.map { Self.push($0) }.joined(separator: ",")
        let projects = #"{"data":{"projects":{"nodes":[\#(numbers.reversed().map { #"{"id":"gid://gitlab/Project/\#($0)","fullPath":"acme/p\#($0)","repository":{"rootRef":"main"}}"# }.joined(separator: ","))]}}}"#
        let report = try await look(reply(Self.user()), events: reply("[\(events)]"), projects: reply(projects), pipelines: [("/pipelines?", reply(Self.pipeline()))]).report
        #expect(report?.builds.map { Set($0.map(\.id.project)) } == ["acme/p11", "acme/p12", "acme/p13", "acme/p14", "acme/p15"])
        #expect(hosts.asked.contains { $0.contains("Project/30\"]") }, "and looks at twenty")
    }

    @Test func aProjectWithoutBuildsDeclinesAndOneThatIsSilentMakesItHalf() async throws {
        func builds(_ pipeline: String) async throws -> CodeAnswer {
            try await look(reply(Self.user(mine: [Self.request()])), events: reply("[\(Self.push(1)),\(Self.push(2))]"), projects: reply(Self.projects((1, "main"), (2, "main"))), pipelines: [("projects/1/", reply(Self.pipeline())), ("projects/2/", pipeline)])
        }
        let switchedOff = try #require(try await builds(reply("{}", status: 403)).report)
        #expect(switchedOff.builds?.count == 1 && !switchedOff.isPartial)
        for silent in [reply("{}", status: 500), reply("junk"), "no answer"] {
            let report = try #require(try await builds(silent).report)
            #expect(report.isPartial && report.builds == nil && report.mine?.count == 1, "\(silent)")
        }
    }

    /// The requests are there already, and asking for them once more would not be allowed.
    @Test func aRefusalToTellTheBuildsLeavesTheRequests() async throws {
        let refused = reply("{}", status: 429, headers: ["RateLimit-Remaining: 0", "RateLimit-Reset: 1798391700"]), user = reply(Self.user(mine: [Self.request()], asked: [Self.request(13)]))
        let events = reply("[\(Self.push(1))]"), projects = reply(Self.projects((1, "main")))
        for answer in [
            try await look(user, events: refused), try await look(user, events: events, projects: refused),
            try await look(user, events: events, projects: projects, pipelines: [("projects/1/", refused)]),
        ] {
            let report = try #require(answer.report)
            #expect(report.mine?.count == 1 && report.asked?.count == 1 && report.builds == nil && report.isPartial)
            #expect(report.refusal == CodeRefusal(until: Date(timeIntervalSince1970: 1_798_391_700)))
        }
        #expect(try await look(user, events: reply("junk")).report?.refusal == nil)
    }

    @Test func aBranchIsAskedForByAnyName() async throws {
        let report = try await look(
            reply(Self.user()), events: reply("[\(Self.push(1, "гілка/я&b=1"))]"), projects: reply(Self.projects((1, "гілка/я&b=1"))),
            pipelines: [("projects/1/pipelines?ref=%D0%B3%D1%96%D0%BB%D0%BA%D0%B0%2F%D1%8F%26b%3D1&per_page=1", reply(Self.pipeline()))]
        ).report
        #expect(report?.builds?.map(\.title) == ["гілка/я&b=1"])
    }

    @Test func halfAnAnswerIsTakenAndSaidToBeHalf() async throws {
        let whole = reply(Self.user(mine: [Self.request()]))
        for events in [reply("junk"), reply("{}", status: 404), "no answer"] {
            let report = try #require(try await look(whole, events: events).report)
            #expect(report.isPartial && report.builds == nil && report.mine?.count == 1)
        }
        for projects in [reply("junk"), reply("{}", status: 404), "no answer"] {
            #expect(try await look(whole, events: reply("[\(Self.push(1))]"), projects: projects).report?.builds == nil)
        }
        for user in [Self.user(mine: [Self.request(), "null"]), Self.user(asked: [#"{"iid":"1"}"#]), Self.user(more: #","errors":[{"message":"m"}]"#)] {
            let report = try #require(try await look(reply(user)).report)
            #expect(report.isPartial && report.mine != nil && report.asked != nil && report.builds == [])
        }
        let one = try #require(try await look(reply(#"{"data":{"currentUser":{"authoredMergeRequests":{"nodes":[]}}}}"#)).report)
        #expect(one.isPartial && one.mine == [] && one.asked == nil)
    }

    @Test func signedOutRefusedOrSilent() async throws {
        #expect(try await look(reply("{}", status: 401)) == .signedOut)
        #expect(try await look(reply("{}", status: 429)) == .refused(until: nil))
        #expect(try await look(reply("{}", status: 404)) == .silent)
        #expect(try await look(reply("{}", status: 500)) == .silent)
        #expect(try await look("nothing") == .silent)
        #expect(try await look(reply("junk")) == .silent)
        #expect(try await look(reply(#"{"data":{"currentUser":null}}"#)) == .signedOut, "so it answers whoever has no login")
        #expect(try await look(reply(#"{"data":{"currentUser":null},"errors":[{"message":"m"}]}"#)) == .silent)
        for body in [#"{"data":{}}"#, #"{"data":null}"#, #"{"data":{"currentUser":"x"}}"#] { #expect(try await look(reply(body)) == .silent, "\(body)") }
        #expect(try await look(reply("{}")) == .silent)
        try hosts.program("glab", "sleep 60")
        let began = ContinuousClock.now
        #expect(await GitLabLogins(programs: hosts.programs, limit: .milliseconds(300)).all()[0].look() == .silent && began.duration(to: .now) < .seconds(10))
    }

    @Test func isThereOnlyForSomeoneWhoHasUsedIt() async throws {
        #expect(GitLabLogins(programs: hosts.programs).all().isEmpty, "without the program there is none")
        try hosts.program("glab", #"[ -z "$GITLAB_TOKEN" ] && [ "$NO_PROMPT$GLAB_CHECK_UPDATE$GLAB_SEND_TELEMETRY" = 1falsefalse ] && printf 'HTTP/2.0 401 x\n\r\n\r\n'"#)
        #expect(GitLabLogins(programs: hosts.programs).all().map(\.login) == [CodeLogin(host: "GitLab")])
        #expect(await GitLabLogins(programs: hosts.programs).all()[0].look() == .signedOut, "it is given no key of ours")
        try FileManager.default.removeItem(at: hosts.folder.file("Library/Application Support/glab-cli/config.yml"))
        #expect(GitLabLogins(programs: hosts.programs).all().isEmpty)
        try hosts.write(".config/glab-cli/config.yml", "")
        #expect(GitLabLogins(programs: hosts.programs).all().count == 1)
    }
}

private extension JSONDecoder {
    static func request(_ text: String) throws -> GitLabRequest {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(GitLabRequest.self, from: Data(text.utf8))
    }
}
