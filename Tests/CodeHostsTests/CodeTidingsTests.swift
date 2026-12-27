@testable import CodeHosts
import Foundation
import Testing

struct CodeTidingsTests {
    /// The book and what is new, fed as the store feeds them.
    private struct Desk {
        var book = CodeBook(), tidings = CodeTidings()
        mutating func hear(_ report: CodeReport, from login: CodeLogin = hub) {
            let isOld = !book.knowsAll(of: login)
            book.hear(report, from: login)
            tidings.hear(book.items(of: login, at: start), of: book.items(at: start), isOld: isOld, at: start)
        }
        var news: [String] { (tidings.failures.map { "failed \($0.name)" } + tidings.reviews.map { "asked \($0.name)" }).sorted() }
    }

    private var desk = Desk()

    private func failed(_ number: Int = 1, commit: String = "c1") -> CodeReport { report(mine: [request(number, build(.failed), commit: commit)]) }
    private let running = report(mine: [request(1, build(.running))])
    private let asked = report(asked: [request(7, build(.failed), role: .reviewer)])

    @Test mutating func whatWasThereBeforeIsNoNews() {
        desk.hear(report(mine: [request(1, build(.failed))], asked: [request(7, role: .reviewer)]))
        #expect(desk.news.isEmpty)
        desk.hear(report(mine: [request(1, build(.failed)), request(2, build(.failed))], asked: [request(7, role: .reviewer), request(8, role: .reviewer)]))
        #expect(desk.news == ["asked #8", "failed #2"])
        desk.hear(failed(9), from: work)
        #expect(!desk.news.contains("failed #9"), "nor from a login that is asked for the first time")
    }

    @Test mutating func aPartThatIsToldLateIsNoNewsEither() {
        desk.hear(report(builds: nil))
        desk.hear(report(builds: [branch(build(.failed))]))
        #expect(desk.news.isEmpty)
        desk.hear(report(builds: [branch(build(.failed), commit: "b2")]))
        #expect(desk.news == ["failed main"])
    }

    @Test mutating func aFailureIsToldOnceForItsCommit() {
        desk.hear(running)
        desk.hear(failed())
        #expect(desk.news == ["failed #1"])
        desk.hear(failed())
        #expect(desk.news == ["failed #1"], "and stays until it was seen")
        desk.tidings.markSeen()
        desk.hear(failed())
        desk.hear(running)
        desk.hear(failed())
        #expect(desk.news.isEmpty, "started again, it failed again")
        desk.hear(failed(commit: "c2"))
        #expect(desk.news == ["failed #1"])
    }

    @Test mutating func whatIsOverIsNoNews() {
        desk.hear(running)
        desk.hear(failed())
        desk.hear(running)
        #expect(desk.news.isEmpty)
        desk.hear(asked)
        #expect(desk.news == ["asked #7"], "and one to review does not count as failed")
        desk.hear(report())
        #expect(desk.news.isEmpty)
        desk.hear(asked)
        #expect(desk.news == ["asked #7"], "asked once more")
    }

    @Test mutating func whatTwoLoginsTellIsNewOnce() {
        desk.hear(report())
        desk.hear(report(), from: work)
        desk.hear(failed())
        desk.hear(failed(), from: work)
        #expect(desk.tidings.failures.count == 1)
        desk.tidings.markSeen()
        desk.hear(failed(), from: work)
        #expect(desk.news.isEmpty)
        desk.hear(report())
        desk.hear(failed())
        #expect(desk.news.isEmpty, "it was there all the time for the other")
    }

    @Test mutating func aLoginThatLeavesTakesItsNewsAlong() {
        desk.hear(report())
        desk.hear(failed())
        desk.book.forget(hub)
        desk.tidings.settle(desk.book.items(at: start), at: start)
        #expect(desk.news.isEmpty)
    }
}

struct CodePaceTests {
    private var pace = CodePace()

    /// In seconds from now on, asked just now.
    private mutating func rest(_ answer: CodeAnswer, isRunning: Bool = false, isWatched: Bool = false, isWanted: Bool = false) -> TimeInterval {
        pace.begin(hub, at: start)
        pace.hear(answer, from: hub, isRunning: isRunning, at: start)
        if isWanted { pace.want() }
        return pace.due(hub, isWatched: isWatched, at: start).timeIntervalSince(start)
    }

    @Test mutating func asksNowThenEveryFiveMinutesOrEveryMinuteWhileItMatters() {
        #expect(pace.due(hub, isWatched: false, at: start) == start)
        #expect(rest(.told(report())) == 300)
        #expect(rest(.told(report()), isRunning: true) == 60)
        #expect(rest(.told(report()), isWatched: true) == 60)
        #expect(rest(.told(report()), isWanted: true) == 60)
        #expect(rest(.told(report())) == 300, "wanted once")
        #expect(rest(.silent, isRunning: true) == 300, "what cannot be reached is not asked more often")
    }

    @Test mutating func whereNobodyIsSignedInItAsksOnceAnHour() {
        #expect(rest(.signedOut) == 3600 && rest(.signedOut, isWanted: true) == 60)
    }

    @Test mutating func aRefusalStandsWhoeverLooks() {
        #expect(rest(.refused(until: start + 1000), isRunning: true, isWatched: true, isWanted: true) == 1000)
        #expect(rest(.refused(until: nil), isWatched: true) == 900)
        #expect(rest(.refused(until: start - 5)) == 60, "its clock may be behind")
        #expect(rest(.told(report())) == 300, "and is over with the next answer")
        #expect(rest(.told(CodeReport(mine: [], asked: [], builds: nil, refusal: CodeRefusal(until: start + 1000))), isRunning: true, isWatched: true) == 1000, "also of a part")
        #expect(rest(.told(CodeReport(mine: [], asked: [], builds: nil, refusal: CodeRefusal(until: nil)))) == 900)
    }

    @Test mutating func aClockThatWasSetBackHoldsNothingUp() {
        _ = rest(.refused(until: start + 1000))
        #expect(pace.due(hub, isWatched: false, at: start - 10) == start - 10)
    }
}
