@testable import CodeHosts
import Foundation
import Testing

struct CodeRowTests {
    private func state(_ item: CodeItem, after minutes: Double = 0) -> CodeState { CodeState.all(of: item, at: start + minutes * 60)[0] }

    @Test func aRequestOfMineSaysWhatNeedsMeFirst() {
        #expect(state(request(1, build(.failed), .conflict)) == .failed)
        #expect(state(request(1, build(.running), .conflict)) == .conflict)
        #expect(state(request(1, build(.running), .changesRequested)) == .changesRequested)
        #expect(state(request(1, build(.failed), isDraft: true)) == .failed)
        #expect(state(request(1, build(.running), .ready, isDraft: true)) == .running)
        #expect(state(request(1, build(.passed), .ready, isDraft: true)) == .draft)
    }

    @Test func isReadyOnlyWhenTheHostSaysSoAndTheBuildPassedOrThereIsNone() {
        #expect(state(request(1, build(.passed), .ready)) == .ready && state(request(1, nil, .ready)) == .ready)
        #expect(state(request(1, build(.running), .ready)) == .running)
        #expect(state(request(1, build(.stopped), .ready)) == .stopped)
        #expect(state(request(1, build(.unknown), .ready)) == .open, "not ready with a build that told nothing")
        #expect(state(request(1, build(.passed), .open)) == .open && state(request(1, build(.passed), .unknown)) == .open)
        #expect(state(request(1, build(.passed), .inReview)) == .inReview && state(request(1, nil, .inReview)) == .inReview)
        #expect(state(request(1, build(.running, 5), .inReview)) == .running && state(request(1, build(.stopped), .inReview)) == .stopped)
        #expect(state(request(1, build(.failed), .inReview)) == .failed && state(request(1, nil, .inReview, isDraft: true)) == .draft)
    }

    /// The host itself says whether one that was skipped, or waits for a manual job, is in the way.
    @Test func oneThatDidNotRunIsInTheWayOnlyWhereTheHostSaysSo() {
        for told in [CodeBuild.State.skipped, .manual] {
            #expect(state(request(1, build(told), .ready)) == .ready)
            #expect(state(request(1, build(told), .ready, isDraft: true)) == .draft && state(request(1, build(told), .conflict)) == .conflict)
        }
        for standing in [CodeRequest.Standing.open, .inReview, .unknown] {
            #expect(state(request(1, build(.skipped), standing)) == .stopped && state(request(1, build(.manual), standing)) == .waitsForJob)
        }
    }

    @Test func allThatIsWrongIsSaidAndNothingElseBesideIt() {
        func all(_ item: CodeItem) -> [CodeState] { CodeState.all(of: item, at: start) }
        #expect(all(request(1, build(.failed), .conflict, asksForChanges: true)) == [.failed, .conflict, .changesRequested])
        #expect(all(request(1, build(.running), .changesRequested)) == [.changesRequested] && all(request(1, build(.failed), .ready)) == [.failed])
        #expect(all(request(1, build(.passed), .ready)) == [.ready] && all(request(1, build(.failed), .conflict, role: .reviewer)) == [.reviewAsked])
    }

    /// Some checks wait for somebody for days. What else is known of the request still counts.
    @Test func aCheckThatNeverEndsHidesNothing() {
        #expect(state(request(1, build(.running, 180), .inReview)) == .inReview)
        #expect(state(request(1, build(.running, 180), .ready)) == .open && state(request(1, build(.running, 180), .open)) == .open)
    }

    @Test func aReviewIsAskedWhateverTheBuildIs() {
        for state in [CodeBuild.State.failed, .running, .passed, .stopped, .unknown] {
            #expect(self.state(request(1, build(state), .conflict, role: .reviewer)) == .reviewAsked)
        }
    }

    @Test func aBranchIsWhatItsBuildIs() {
        let states: [(CodeBuild.State, CodeState)] = [(.passed, .passed), (.failed, .failed), (.running, .running), (.stopped, .stopped), (.skipped, .stopped), (.manual, .waitsForJob), (.unknown, .unknown)]
        for (told, shown) in states { #expect(state(branch(build(told))) == shown) }
        #expect(state(branch(nil)) == .unknown)
    }

    @Test func oneThatRunsForTwoHoursIsNotBelieved() {
        #expect(state(request(1, build(.running, 119))) == .running && state(request(1, build(.running, 120))) == .open)
        #expect(state(branch(build(.running, 121))) == .unknown)
        #expect(state(branch(build(.failed, 500))) == .failed)
    }

    /// In minutes. The last change of a request is not when its state began: a word written there changes it too.
    @Test func tellsSinceWhenOnlyWhereThatIsKnown() {
        func began(_ item: CodeItem) -> Double? { CodeRow(item, at: start).status.began.map { start.timeIntervalSince($0) / 60 } }
        for state in [CodeBuild.State.failed, .passed, .stopped, .manual] { #expect(began(branch(build(state, 7))) == 7) }
        #expect(began(request(1, build(.failed, 5), .conflict, ago: 1, since: 3)) == 5 && began(request(1, build(.stopped, 5), ago: 1)) == 5)
        #expect(began(request(1, build(.failed, 5), role: .reviewer, ago: 1, since: 90)) == 90 && began(request(1, nil, .changesRequested, ago: 1, since: 50)) == 50)
        #expect(began(request(1, role: .reviewer, ago: 1)) == nil && began(request(1, nil, .changesRequested, ago: 1)) == nil)
        for item in [
            request(1, build(.passed), .conflict, ago: 1, since: 3), request(1, build(.passed), .ready, ago: 1, since: 3), request(1, build(.passed), .inReview, ago: 1),
            request(1, build(.passed), .open, ago: 1), request(1, build(.passed), isDraft: true, ago: 1), branch(build(.unknown)), branch(nil),
        ] { #expect(began(item) == nil, "\(CodeRow(item, at: start).status.state)") }
        #expect(began(branch(build(.running))) == nil, "it moves as it goes on")
        #expect(began(branch(CodeBuild(.failed, since: start, isCertain: false))) == nil)
    }

    @Test func onlyABuildThatIsOverHasEnded() {
        for state in [CodeBuild.State.passed, .failed, .stopped, .skipped, .manual] { #expect(build(state).ended == build(state).since) }
        for state in [CodeBuild.State.running, .unknown] { #expect(build(state).ended == nil) }
    }

    @Test func orElseWhenAnythingChanged() {
        func latest(_ item: CodeItem) -> Double { start.timeIntervalSince(CodeRow(item, at: start).status.latest) / 60 }
        #expect(latest(request(1, build(.passed, 5), .conflict, ago: 30)) == 30 && latest(request(1, build(.running, 5), ago: 30)) == 5)
        #expect(latest(request(1, build(.failed, 5), ago: 1)) == 5 && latest(request(1, role: .reviewer, ago: 1, since: 90)) == 90)
    }

    @Test func aTitleIsShownWithoutWhatIsNotToBeSeen() {
        func title(_ text: String) -> String {
            CodeItem(id: .init(host: "", project: "", name: ""), title: text, link: nil, commit: "", changed: start, build: nil, request: nil).title
        }
        #expect(title("Fix \u{202E}txt\u{2066}.exe\u{0}\n\u{1B}[0m") == "Fix txt.exe[0m")
        #expect(title("Привіт 👩‍🚀 é") == "Привіт 👩‍🚀 é")
    }

    @Test func onlyAPageOfTheHostItselfIsALink() {
        #expect(CodeLink("https://github.com/acme/rocket/pull/1", on: "github.com")?.url.absoluteString == "https://github.com/acme/rocket/pull/1")
        #expect(CodeLink("HTTPS://GitHub.com/a", on: "github.com") != nil)
        for text in [
            "http://github.com/a", "https://github.com.example.org/a", "https://example.org/github.com", "https://github.com@example.org/a",
            "https://me@github.com/a", "https://:x@github.com/a", "https://github.com:8443/a", "file:///etc/hosts", "javascript:alert(1)", "/a", "", "https://gist.github.com/a",
        ] { #expect(CodeLink(text, on: "github.com") == nil, "\(text)") }
        #expect(CodeLink(nil, on: "github.com") == nil)
    }
}

struct CodeListTests {
    private func names(_ rows: [CodeRow]) -> [String] { rows.map(\.item.id.name) }
    private func rows(_ report: CodeReport) -> [CodeRow] {
        var book = CodeBook()
        book.hear(report, from: hub)
        return book.rows(at: start)
    }

    @Test func whatNeedsTheUserComesFirstAndTheNewestOfIt() {
        let rows = rows(report(
            mine: [request(1, nil, .open), request(2, build(.running)), request(3, nil, .ready), request(4, build(.failed, 50)), request(5, nil, .conflict, ago: 10), request(6, nil, .changesRequested, ago: 20)],
            asked: [request(7, role: .reviewer)], builds: [branch(build(.failed, 15), "main"), branch(build(.running, 1), "next")]
        ))
        #expect(names(rows) == ["#5", "main", "#6", "#4", "#7", "#3", "next", "#2", "#1"])
    }

    @Test func aWordWrittenInARequestDoesNotBringItForward() {
        let rows = rows(report(asked: [request(1, role: .reviewer, ago: 1, since: 9000), request(2, role: .reviewer, ago: 60, since: 60)]))
        #expect(names(rows) == ["#2", "#1"])
    }

    @Test func aListIsEmptyOnlyWithoutRows() {
        #expect(!CodeList(rows(report(mine: [request(1), request(2, isDraft: true)]))).isEmpty)
        #expect(CodeList().isEmpty && CodeList([]).isEmpty)
    }

    @Test func tellsItsGroupsTheMostUrgentAndHowManyThereAre() {
        let list = CodeList(rows(report(
            mine: [request(1), request(2, nil, .ready), request(3, build(.failed)), request(4, nil, .ready, ago: 40)], asked: [request(5, role: .reviewer)]
        )))
        #expect(list.groups.map(\.kind) == [.broken, .asked, .ready, .rest], "one with nothing in it is left out")
        #expect(list.groups.map { names($0.rows) } == [["#3"], ["#5"], ["#2", "#4"], ["#1"]])
        #expect(list.first?.id.name == "#3" && list.count(of: .ready) == 2 && list.count(of: .asked) == 1 && list.count(of: .running) == 0)
        #expect(CodeList().groups.isEmpty && CodeList().first == nil)
    }

    @Test func everyStateBelongsToOneGroup() {
        let kinds = Dictionary(grouping: CodeState.allCases, by: \.kind)
        #expect(kinds == [
            .broken: [.failed, .conflict, .changesRequested], .asked: [.reviewAsked], .ready: [.ready], .running: [.running], .rest: [.inReview, .passed, .open, .draft, .stopped, .waitsForJob, .unknown],
        ])
    }

    /// One of long ago asks nothing of the user any more, whatever is wrong with it. It is still open, so it is still there.
    @Test func aRequestThatNobodyHasTouchedForTwoWeeksIsAmongTheRest() {
        let day = 24 * 60.0
        let rows = rows(report(
            mine: [
                request(1, build(.failed, 14 * day), ago: 14 * day), request(2, nil, .conflict, ago: 14 * day - 1), request(3, nil, .changesRequested, ago: 800 * day), request(4, nil, .ready, ago: 20 * day),
                request(5, build(.failed, 60), ago: 30 * day), request(6, nil, .conflict, ago: 1100 * day), request(9, build(.failed, 20 * day), ago: day),
            ],
            asked: [request(7, role: .reviewer, ago: 90 * day), request(8, role: .reviewer, ago: 90 * day, since: day)]
        )), list = CodeList(rows)
        #expect(list.groups.map(\.kind) == [.broken, .asked, .rest])
        #expect(list.groups.map { names($0.rows) } == [["#5", "#2", "#9"], ["#8"], ["#1", "#4", "#7", "#3", "#6"]], "a build that failed an hour ago, a word of yesterday and a review asked then are something new")
        #expect(list.count(of: .broken) == 3 && list.count(of: .ready) == 0)
        #expect(rows.last?.status.state == .conflict, "it says what it is")
    }

    @Test func equalOnesKeepTheirPlaces() {
        #expect(names(rows(report(mine: [request(2), request(1), request(3)]))) == ["#1", "#2", "#3"])
    }
}

struct CodeBookTests {
    @Test func whatTwoLoginsSeeIsThereOnce() {
        var book = CodeBook()
        book.hear(report(mine: [request(1, build(.passed), .open)]), from: hub)
        book.hear(report(asked: [request(1, role: .reviewer), request(2, role: .reviewer)]), from: work)
        #expect(book.rows(at: start).map(\.status.state) == [.reviewAsked, .reviewAsked], "and as the one that needs the user more")
        #expect(book.items(of: hub, at: start).count == 1 && book.logins == [hub, work])
        book.forget(work)
        #expect(book.rows(at: start).map(\.status.state) == [.open])
    }

    @Test func aPartThatWasNotToldStaysAsItWas() {
        var book = CodeBook()
        book.hear(report(mine: [request(1)], asked: nil), from: hub)
        #expect(!book.knowsAll(of: hub) && !book.knowsAll(of: lab))
        book.hear(report(mine: nil, asked: [request(2, role: .reviewer)], builds: nil), from: hub)
        #expect(book.rows(at: start).count == 2 && book.knowsAll(of: hub))
        book.hear(report(), from: hub)
        #expect(book.rows(at: start).isEmpty && book.logins == [hub])
    }

    @Test func oneThatIsSignedOutIsKnownAndHasNothing() {
        var book = CodeBook()
        book.empty(hub)
        #expect(book.logins.isEmpty, "it has never told anything")
        book.hear(report(mine: [request(1)]), from: hub)
        book.empty(hub)
        #expect(book.logins == [hub] && book.rows(at: start).isEmpty && !book.knowsAll(of: hub))
    }

    @Test func aReportWithoutAPartIsPartial() {
        #expect(!report().isPartial && report(mine: nil).isPartial && report(asked: nil).isPartial && report(builds: nil).isPartial)
        #expect(CodeReport(mine: [], asked: [], builds: [], isPartial: true).isPartial)
        #expect(CodeReport(mine: [], asked: [], builds: [], refusal: CodeRefusal(until: nil)).isPartial)
    }

    @Test func aBuildOfABranchIsForgottenAfterAWeek() {
        var book = CodeBook()
        let day = 24 * 60.0
        book.hear(report(mine: [request(1, build(.failed, 30 * day))], builds: [branch(build(.failed, 7 * day - 1), "a"), branch(build(.failed, 7 * day), "b"), branch(nil, "c")]), from: hub)
        #expect(Set(book.rows(at: start).map(\.item.id.name)) == ["a", "#1"], "a request stays as long as it is open")
    }

    @Test func knowsWhetherTheUserWaitsForABuild() {
        func isBuilding(_ report: CodeReport, of login: CodeLogin = hub, after minutes: Double = 0) -> Bool {
            var book = CodeBook()
            book.hear(report, from: hub)
            return book.isBuilding(for: login, at: start + minutes * 60)
        }
        #expect(isBuilding(report(mine: [request(1, build(.running))])) && isBuilding(report(builds: [branch(build(.running))])))
        #expect(isBuilding(report(mine: [request(1, build(.running), .conflict)])), "whatever its row says")
        #expect(!isBuilding(report(asked: [request(1, build(.running), role: .reviewer)])), "one to review is not waited for")
        #expect(!isBuilding(report(mine: [request(1, build(.running))]), of: work) && !isBuilding(report(mine: [request(1, build(.running))]), after: 120))
        #expect(!isBuilding(report(mine: [request(1, build(.failed)), request(2)])))
    }

    @Test func aLoginIsNamedOnOneLineWithAllItsSigns() {
        #expect(CodeLogin(host: "GitHub", profile: "a\u{202E}b\nc").profile == "a⟨U+202E⟩b⟨U+000A⟩c")
        #expect(CodeLogin(host: "GitHub", profile: "work").profile == "work" && CodeLogin(host: "GitHub").profile == nil)
    }
}
