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
        _ number: Int = 12, build: String? = "SUCCESS", mergeable: String = "MERGEABLE", review: String? = nil, isDraft: Bool = false, more: String = ""
    ) -> String {
        """
        {"id":"PR_\(number)","number":\(number),"title":"Paint the rocket","url":"https://github.com/acme/rocket/pull/\(number)","isDraft":\(isDraft),
        "mergeable":"\(mergeable)","reviewDecision":\(review.map { "\"\($0)\"" } ?? "null"),"updatedAt":"2026-12-27T17:12:00Z",
        "repository":{"nameWithOwner":"acme/rocket"},"commits":{"nodes":[{"commit":\(commit(build))}]}\(more)}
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

    private func look(_ body: String, status: Int = 200, headers: [String] = [], merge: String? = nil, merging: String? = nil) async throws -> CodeAnswer {
        try hosts.program("gh", answers: [
            ("mergeStateStatus", merging ?? reply(merge.map { #"{"data":{"nodes":[{"id":"PR_12","mergeStateStatus":"\#($0)"}]}}"# } ?? "{}")),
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

    /// It says of a conflict and of a review at once, and of a conflict for a while that it does not know.
    @Test func aConflictTakesNothingAwayFromAReview() async throws {
        for (mergeable, knows) in [("CONFLICTING", true), ("MERGEABLE", true), ("UNKNOWN", false)] {
            let asked = try #require(try await mine(Self.request(mergeable: mergeable, review: "CHANGES_REQUESTED"))?.request)
            #expect(asked.asksForChanges && asked.knowsConflict == knows)
            let waits = try #require(try await mine(Self.request(mergeable: mergeable, review: "REVIEW_REQUIRED"))?.request)
            #expect(!waits.asksForChanges && waits.knowsConflict == knows)
        }
    }

    @Test func whetherARequestIsReadyMayBeRefusedOrNotTold() async throws {
        let one = Self.all(mine: [Self.request()])
        let refused = try #require(try await look(one, merging: reply("{}", status: 429, headers: ["Retry-After: 1000"])).report)
        #expect(refused.mine?.count == 1 && refused.isPartial && refused.refusal?.until.map { abs($0.timeIntervalSinceNow - 1000) < 30 } == true)
        for silence in [reply("{}", status: 502), reply("junk"), "nothing"] {
            let report = try #require(try await look(one, merging: silence).report)
            #expect(report.mine?.first?.request?.standing == .unknown && report.isPartial && report.refusal == nil)
        }
        #expect(try await look(one, merge: "CLEAN").report?.isPartial == false)
    }

    /// A request is changed by every word that is written in it, so that is not when the review was asked.
    @Test func tellsWhenAReviewWasAsked() async throws {
        func asked(_ events: String...) async throws -> Date? {
            let request = Self.request(more: #","timelineItems":{"nodes":[\#(events.joined(separator: ","))]}"#)
            return try #require(try await look(Self.all(asked: [request])).report?.asked?.first).request?.since
        }
        func event(_ day: Int, _ who: String) -> String { #"{"createdAt":"2026-12-\#(day)T10:00:00Z","requestedReviewer":\#(who)}"# }
        let me = #"{"__typename":"User","login":"me"}"#, ann = #"{"__typename":"User","login":"ann"}"#, team = #"{"__typename":"Team"}"#
        #expect(try await asked(event(10, me), event(12, me), event(13, ann), event(14, team)) == at("2026-12-12T10:00:00Z"), "the last time, and not somebody else")
        #expect(try await asked(event(10, ann), event(11, team)) == at("2026-12-11T10:00:00Z"))
        #expect(try await asked(event(11, "null")) == at("2026-12-11T10:00:00Z"), "a team that may not be seen")
        let bot = #"{"__typename":"Bot"}"#
        #expect(try await asked(event(10, bot)) == nil, "it has no login either, and is no team")
        #expect(try await asked(event(10, team), event(11, bot)) == at("2026-12-10T10:00:00Z"))
        #expect(try await asked(event(10, team), event(11, team)) == nil, "which of the two is the user's is not known")
        #expect(try await asked(event(10, ann)) == nil)
        #expect(try await asked("{}") == nil)
        #expect(try await look(Self.all(asked: [Self.request()])).report?.asked?.first?.request?.since == nil)
        let nobody = Self.all(asked: [Self.request(more: #","timelineItems":{"nodes":[\#(event(10, team))]}"#)]).replacing(#""viewer":{"login":"me","#, with: #""viewer":{"#)
        #expect(try await look(nobody).report?.asked?.first?.request?.since == nil, "who the user is was not told")
    }

    @Test func tellsWhenChangesWereRequested() async throws {
        let reviews = #","latestOpinionatedReviews":{"nodes":[{"state":"CHANGES_REQUESTED","submittedAt":"2026-12-10T10:00:00Z"},{"state":"CHANGES_REQUESTED","submittedAt":"2026-12-12T10:00:00Z"},{"state":"APPROVED","submittedAt":"2026-12-14T10:00:00Z"},{"state":"CHANGES_REQUESTED","submittedAt":null}]}"#
        #expect(try await mine(Self.request(review: "CHANGES_REQUESTED", more: reviews))?.request?.since == at("2026-12-12T10:00:00Z"))
        #expect(try await mine(Self.request(mergeable: "CONFLICTING", review: "CHANGES_REQUESTED", more: reviews))?.request?.since == at("2026-12-12T10:00:00Z"), "beside the conflict")
        #expect(try await mine(Self.request(review: "CHANGES_REQUESTED"))?.request?.since == nil)
    }

    @Test func aBuildElsewhereHasNoTimeOfItsOwn() async throws {
        let bare = Self.request(build: "FAILURE").replacing(#"{"updatedAt":"2026-12-27T17:10:00Z"},{"updatedAt":"2026-12-27T17:05:00Z"}"#, with: "")
        #expect(try await mine(bare)?.build == CodeBuild(.failed, since: at("2026-12-27T17:00:00Z"), isCertain: false))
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
