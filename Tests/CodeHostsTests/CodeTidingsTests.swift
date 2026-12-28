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
            tidings.hear(book.items(of: login, at: start), of: book.items(at: start), isOld: isOld)
        }
        var news: [String] { tidings.reviews.map(\.name).sorted() }
    }

    private var desk = Desk()

    private func asked(_ numbers: Int...) -> CodeReport { report(mine: [request(1, build(.failed))], asked: numbers.map { request($0, role: .reviewer) }) }

    @Test mutating func whatWasThereBeforeIsNoNews() {
        desk.hear(asked(7))
        #expect(desk.news.isEmpty)
        desk.hear(asked(7, 8))
        #expect(desk.news == ["#8"], "and what is mine is no review")
        desk.hear(asked(9), from: work)
        #expect(desk.news == ["#8"], "nor from a login that is asked for the first time")
    }

    @Test mutating func itStaysUntilItWasSeenOrIsOver() {
        desk.hear(report())
        desk.hear(asked(7))
        desk.hear(asked(7))
        #expect(desk.news == ["#7"])
        desk.tidings.markSeen()
        desk.hear(asked(7))
        #expect(desk.news.isEmpty)
        desk.hear(report())
        desk.hear(asked(7))
        #expect(desk.news == ["#7"], "asked once more")
        desk.hear(report())
        #expect(desk.news.isEmpty)
    }

    @Test mutating func whatTwoLoginsTellIsNewOnce() {
        desk.hear(report())
        desk.hear(report(), from: work)
        desk.hear(asked(7))
        desk.hear(asked(7), from: work)
        #expect(desk.news == ["#7"])
        desk.tidings.markSeen()
        desk.hear(report())
        desk.hear(asked(7))
        #expect(desk.news.isEmpty, "it was there all the time for the other")
    }

    @Test mutating func aLoginThatLeavesTakesItsNewsAlong() {
        desk.hear(report())
        desk.hear(asked(7))
        desk.book.forget(hub)
        desk.tidings.settle(desk.book.items(at: start))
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
