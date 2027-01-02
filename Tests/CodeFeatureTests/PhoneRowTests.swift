@testable import CodeFeature
@testable import CodeHosts
import Foundation
@testable import HubKit
import PhoneWords
import Testing
import TestSupport

/// What the phone is told of builds and requests, and that it is told nothing of all else.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct PhoneRowTests {
    private func phone(_ item: CodeItem) -> PhoneFact? { CodeRow(item, at: CodeDesk.start).phone }

    @Test func onlyAFailedBuildAndAReviewAreTold() {
        #expect(phone(CodeDesk.item(1, "secret", .failed)) == .build(in: "acme/rocket") && phone(CodeDesk.branch(.failed)) == .build(in: "acme/moon"))
        #expect(phone(CodeDesk.item(1, "secret", .failed, .conflict, asksForChanges: true)) == .build(in: "acme/rocket"))
        #expect(phone(CodeDesk.item(1, "secret", role: .reviewer)) == .review(in: "acme/rocket"))
        let quiet = [
            CodeDesk.item(1, "x", .passed, .conflict), CodeDesk.item(1, "x", .passed, asksForChanges: true), CodeDesk.item(1, "x", .passed, .ready), CodeDesk.item(1, "x", .running), CodeDesk.item(1, "x", .stopped),
            CodeDesk.item(1, "x", .passed, .inReview), CodeDesk.item(1, isDraft: true), CodeDesk.branch(.passed), CodeDesk.branch(.running),
        ]
        for item in quiet { #expect(phone(item) == nil, "\(item)") }
    }

    /// Nothing of a title, a branch or a number: what is there to be told is equal to what has none.
    @Test func theHubIsToldOfWhatIsNew() async {
        let host = FakeHost(), desk = CodeDesk(host)
        host.say(.told(CodeReport(mine: [], asked: [], builds: [])))
        desk.run()
        #expect(await eventually { !desk.waited.isEmpty })
        host.say(mine: [CodeDesk.item(1, "secret", .failed), CodeDesk.item(2, "secret", nil, .conflict)], asked: [CodeDesk.item(3, "secret", role: .reviewer, project: "acme/shop-api")], builds: [])
        desk.pass(300)
        #expect(await eventually { desk.module.happenings().count == 3 })
        let told = desk.module.happenings().map(\.phone)
        #expect(Set(told.map { "\(String(describing: $0?.thing))" }).count == 3 && told.contains(.build(in: "acme/rocket")) && told.contains(nil) && told.contains(.review(in: "acme/shop-api")))
        #expect(told.compactMap { $0?.project?.words }.sorted() == ["rocket", "shop api"])
        await desk.stop()
    }
}
