@testable import CodeHosts
import Foundation
@testable import GitHubCode
import Testing
import TestSupport

@Suite(.timeLimit(.minutes(1)))
struct GitHubTests {
    private let hosts: FakeHosts
    init() throws {
        hosts = try FakeHosts()
        try hosts.write(".config/gh/hosts.yml", "")
    }

    private static func commit(_ state: String?, _ more: String = "") -> String {
        """
        {"oid":"c1","committedDate":"2026-12-27T17:00:00Z","statusCheckRollup":\(state.map { #"{"state":"\#($0)"}"# } ?? "null"),
        "checkSuites":{"nodes":[{"updatedAt":"2026-12-27T17:10:00Z"},{"updatedAt":"2026-12-27T17:05:00Z"}]}\(more)}
        """
    }

    private static func request(
        _ number: Int = 12, build: String? = "SUCCESS", mergeable: String = "MERGEABLE", review: String? = nil, isDraft: Bool = false
    ) -> String {
        """
        {"id":"PR_\(number)","number":\(number),"title":"Paint the rocket","url":"https://github.com/acme/rocket/pull/\(number)","isDraft":\(isDraft),
        "mergeable":"\(mergeable)","reviewDecision":\(review.map { "\"\($0)\"" } ?? "null"),"updatedAt":"2026-12-27T17:12:00Z",
        "repository":{"nameWithOwner":"acme/rocket"},"commits":{"nodes":[{"commit":\(commit(build))}]}}
        """
    }

    private static func project(_ name: String, author: String?, build: String? = "FAILURE") -> String {
        let author = author.map { #"{"user":{"login":"\#($0)"}}"# } ?? "null"
        return #"{"nameWithOwner":"acme/\#(name)","defaultBranchRef":{"name":"main","target":\#(commit(build, #","url":"https://github.com/acme/\#(name)/commit/c1","author":\#(author)"#))}}"#
    }

    private static func all(mine: [String] = [], asked: [String] = [], projects: [String] = [], more: String = "") -> String {
        func nodes(_ list: [String]) -> String { #"{"nodes":[\#(list.joined(separator: ","))]}"# }
        return #"{"data":{"mine":\#(nodes(mine)),"asked":\#(nodes(asked)),"viewer":{"login":"me","repositoriesContributedTo":\#(nodes(projects))}}\#(more)}"#
    }

    private func look(_ body: String, status: Int = 200, headers: [String] = [], merge: String? = nil) async throws -> CodeAnswer {
        try hosts.program("gh", answers: [
            ("mergeStateStatus", reply(merge.map { #"{"data":{"nodes":[{"id":"PR_12","mergeStateStatus":"\#($0)"}]}}"# } ?? "{}")),
            ("review-requested:@me", reply(body, status: status, headers: headers)),
        ])
        return await (try #require(GitHubLogins(programs: hosts.programs, limit: .seconds(20)).all().first)).look()
    }

    private func mine(_ request: String, merge: String? = nil) async throws -> CodeItem? { try await look(Self.all(mine: [request]), merge: merge).report?.mine?.first }

    @Test func tellsRequestsAndBuilds() async throws {
        let report = try #require(try await look(Self.all(
            mine: [Self.request(build: "FAILURE")], asked: [Self.request(13)],
            projects: [Self.project("rocket", author: "me"), Self.project("moon", author: "ann"), Self.project("sun", author: nil), Self.project("mars", author: "me", build: nil), #"{"nameWithOwner":"acme/empty","defaultBranchRef":null}"#]
        )).report)
        #expect(!report.isPartial)
        #expect(report.mine == [CodeItem(
            id: .init(host: "GitHub", project: "acme/rocket", name: "#12"), title: "Paint the rocket", link: CodeLink("https://github.com/acme/rocket/pull/12", on: "github.com"),
            commit: "c1", changed: at("2026-12-27T17:12:00Z"), build: CodeBuild(.failed, since: at("2026-12-27T17:10:00Z")), request: CodeRequest(role: .author, isDraft: false, standing: .open)
        )])
        #expect(report.asked?.map(\.id.name) == ["#13"] && report.asked?.first?.request?.role == .reviewer)
        #expect(report.builds == [CodeItem(
            id: .init(host: "GitHub", project: "acme/rocket", name: "main"), title: "main", link: CodeLink("https://github.com/acme/rocket/commit/c1", on: "github.com"),
            commit: "c1", changed: at("2026-12-27T17:00:00Z"), build: CodeBuild(.failed, since: at("2026-12-27T17:10:00Z")), request: nil
        )], "what others have broken is not told, nor what nobody builds")
        #expect(hosts.asked.count == 1 && hosts.asked[0].hasPrefix("api --include --hostname github.com graphql -f query=query"))
        #expect(hosts.asked[0].hasSuffix("| \(hosts.folder.url.path)/.config/gh"))
    }

    @Test(arguments: [
        ("SUCCESS", CodeBuild.State.passed), ("FAILURE", .failed), ("ERROR", .failed), ("PENDING", .running), ("EXPECTED", .running), ("SOMETHING_NEW", .unknown),
    ])
    func eachStateOfABuild(said: String, state: CodeBuild.State) async throws {
        #expect(try await mine(Self.request(build: said))?.build == CodeBuild(state, since: at("2026-12-27T17:10:00Z")))
    }

    @Test func aBuildThatIsNotThereOrNotUnderstood() async throws {
        #expect(try await mine(Self.request(build: nil), merge: "CLEAN")?.build == nil)
        let odd = Self.request().replacing(#""oid":"c1","#, with: "")
        let item = try #require(try await mine(odd, merge: "CLEAN"))
        #expect(item.build == CodeBuild(.unknown, since: at("2026-12-27T17:12:00Z")) && item.commit == "" && item.request?.standing != .ready)
    }

    @Test func aRequestIsReadyOnlyWhenGitHubSaysSo() async throws {
        for (word, standing) in [
            ("CLEAN", CodeRequest.Standing.ready), ("HAS_HOOKS", .ready), ("BLOCKED", .open), ("BEHIND", .open), ("UNSTABLE", .open), ("DRAFT", .open), ("DIRTY", .conflict),
            ("UNKNOWN", .unknown), ("SOMETHING_NEW", .unknown), (nil, .unknown),
        ] { #expect(try await mine(Self.request(review: "APPROVED"), merge: word)?.request?.standing == standing, "\(word ?? "nothing")") }
        #expect(hosts.asked.last?.contains("-f ids[]=PR_12 |") == true && hosts.asked.count == 20)
    }

    @Test func oneWithAHindranceIsNotAskedForAgain() async throws {
        for (request, standing) in [
            (Self.request(mergeable: "CONFLICTING", review: "CHANGES_REQUESTED"), CodeRequest.Standing.conflict), (Self.request(review: "CHANGES_REQUESTED"), .changesRequested),
            (Self.request(review: "REVIEW_REQUIRED"), .inReview), (Self.request(mergeable: "UNKNOWN", review: "REVIEW_REQUIRED"), .inReview), (Self.request(mergeable: "CONFLICTING", review: "REVIEW_REQUIRED"), .conflict), (Self.request(isDraft: true), .open), (Self.request(build: "PENDING"), .open),
            (Self.request(mergeable: "UNKNOWN"), .unknown), (Self.request(mergeable: "SOMETHING_NEW"), .unknown), (Self.request(review: "SOMETHING_NEW"), .unknown),
        ] { #expect(try await mine(request, merge: "CLEAN")?.request?.standing == standing, "\(request)") }
        #expect(hosts.asked.count == 10)
        #expect(try await mine(Self.request(isDraft: true))?.request?.isDraft == true)
    }

    @Test func halfAnAnswerIsTakenAndSaidToBeHalf() async throws {
        let errors = #","errors":[{"type":"FORBIDDEN","message":"m"},{"message":"m"}]"#
        let some = try #require(try await look(Self.all(mine: [Self.request(build: "FAILURE")], more: errors)).report)
        #expect(some.isPartial && some.mine?.count == 1 && some.asked == [] && some.builds == [])
        for list in [Self.all(mine: ["null", Self.request(build: "FAILURE")]), Self.all(asked: [#"{"number":1}"#]), Self.all(projects: ["null"])] {
            let report = try #require(try await look(list).report)
            #expect(report.isPartial && report.mine != nil && report.asked != nil && report.builds != nil)
        }
        let one = try #require(try await look(#"{"data":{"mine":{"nodes":[]},"asked":null}}"#).report)
        #expect(one.isPartial && one.mine == [] && one.asked == nil && one.builds == nil)
    }

    @Test func signedOutRefusedOrSilent() async throws {
        #expect(try await look("{}", status: 401) == .signedOut)
        #expect(try await look("{}", status: 429, headers: ["Retry-After: x"]) == .refused(until: nil))
        #expect(try await look("{}", status: 502) == .silent)
        #expect(try await look("{}", status: 404) == .silent)
        #expect(try await look("junk") == .silent)
        #expect(try await look("{}") == .silent)
        #expect(try await look(#"{"data":null}"#) == .silent)
        let spent = try await look(#"{"errors":[{"type":"RATE_LIMITED"}]}"#, headers: ["X-Ratelimit-Remaining: 0", "X-Ratelimit-Reset: 1798391700"])
        #expect(spent == .refused(until: Date(timeIntervalSince1970: 1_798_391_700)), "GitHub says it with a status of 200")
        try hosts.program("gh", "exit 4")
        #expect(await GitHubLogins(programs: hosts.programs).all()[0].look() == .signedOut)
        try hosts.program("gh", "sleep 60")
        #expect(await GitHubLogins(programs: hosts.programs, limit: .milliseconds(300)).all()[0].look() == .silent)
    }

    @Test func eachFolderWithALoginIsOne() async throws {
        #expect(GitHubLogins(programs: hosts.programs).all().isEmpty, "without the program there is none")
        try hosts.program("gh", #"[ -z "$GH_TOKEN" ] && [ "$GH_PROMPT_DISABLED$GH_NO_UPDATE_NOTIFIER" = 11 ] && exit 4"#)
        for path in ["gh-work/hosts.yml", "gh-dash/config.yml", "ghost/hosts.yml", "gh-a b/hosts.yml"] { try hosts.write(".config/" + path, "") }
        let logins = GitHubLogins(programs: hosts.programs).all()
        #expect(logins.map(\.login) == [CodeLogin(host: "GitHub"), CodeLogin(host: "GitHub", profile: "a b"), CodeLogin(host: "GitHub", profile: "work")])
        #expect(await logins[0].look() == .signedOut, "it is given no key of ours, and asks nothing of its own")
        try FileManager.default.removeItem(at: hosts.folder.file(".config"))
        #expect(GitHubLogins(programs: hosts.programs).all().isEmpty)
    }
}
