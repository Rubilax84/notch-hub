import Foundation
@testable import Limits
import Synchronization
import Testing

private let now = Date(timeIntervalSince1970: 1_798_391_700) // 2026-12-27 17:15 UTC
private let hour: TimeInterval = 3600

private func window(_ percent: Double, _ minutes: Int = 300, in hours: Double? = 2, models: String? = nil) -> LimitWindow {
    LimitWindow(minutes: minutes, models: models, percent: percent, resets: hours.map { now + $0 * hour })!
}

private func reading(_ windows: [LimitWindow], of agent: String = "Claude", _ profile: String? = nil, ago: Double? = 0) -> LimitReading {
    LimitReading(owner: LimitOwner(agent: agent, profile: profile), windows: windows, asOf: ago.map { now - $0 * hour })
}

struct LimitWindowTests {
    @Test(arguments: [(0.0, 0), (0.4, 0), (89.5, 90), (99, 99), (99.6, 99), (100, 100), (130, 100), (.infinity, 100)])
    func isFullOnlyWhenNothingIsLeft(percent: Double, shown: Int) { #expect(window(percent).percent == shown) }

    @Test func whatCannotBeIsNoWindow() {
        #expect(LimitWindow(minutes: 300, percent: -1, resets: nil) == nil)
        #expect(LimitWindow(minutes: 300, percent: .nan, resets: nil) == nil)
        #expect(LimitWindow(minutes: 0, percent: 1, resets: nil) == nil)
    }

    @Test func isNearFromNinety() {
        #expect([89.4, 90, 100].map { window($0).isNear } == [false, true, true])
        #expect([300, 1440, 10_079, 10_080, 43_200].map { window(1, $0).isLong } == [false, false, false, true, true])
    }
}

struct LimitBookTests {
    private func lines(_ readings: [LimitReading]..., at later: Double = 0) -> [LimitLine] {
        var book = LimitBook()
        readings.forEach { book.hear($0, at: now) }
        return book.lines(at: now + later * hour)
    }

    @Test func theFullestWindowOfEachKindIsShownAndTheFullestOfAllSpeaks() throws {
        let line = try #require(lines([reading([window(10), window(30, models: "A"), window(20, 10_080, in: 40), window(80, 10_080, in: 50, models: "B")])]).first)
        #expect(line.short?.percent == 30 && line.long?.models == "B" && line.front == line.long)
        let week = try #require(lines([reading([window(5, 10_080, in: 40)])]).first)
        #expect(week.short == nil && week.long == week.front)
        let day = try #require(lines([reading([window(5)])]).first)
        #expect(day.long == nil && day.short == day.front)
    }

    @Test func ofTwoAsFullTheOneThatLastsLongerSpeaks() {
        #expect(lines([reading([window(100, 10_080, in: 60), window(100, in: 2)])]).first?.front.isLong == true)
        #expect(lines([reading([window(50, in: nil), window(50, 10_080, in: 60)])]).first?.front.isLong == true)
    }

    @Test func thoseNearestToTheirLimitComeFirstThenByName() {
        let readings = [
            reading([window(40)], of: "Codex"), reading([window(40)], of: "Claude", "work"), reading([window(40)], of: "Claude"), reading([window(95)], of: "Antigravity"),
        ]
        #expect(lines(readings).map { "\($0.owner.agent) \($0.owner.profile ?? "-")" } == ["Antigravity -", "Claude -", "Claude work", "Codex -"])
    }

    @Test func theFreshestFigureWinsInWhateverOrderTheyCome() {
        let old = [reading([window(10)], ago: 1)], new = [reading([window(20)], ago: 0.5)], undated = [reading([window(30)], ago: nil)]
        #expect(lines(old, new).map(\.front.percent) == [20] && lines(new, old).map(\.front.percent) == [20])
        #expect(lines(undated, old).map(\.front.percent) == [10] && lines(old, undated).map(\.front.percent) == [10], "one without an age never wins")
        #expect(lines(undated).map(\.asOf) == [nil], "but it is better than nothing")
        #expect(lines([reading([window(1)], ago: nil)], [reading([window(2)], ago: nil)]).map(\.front.percent) == [2])
        #expect(lines([reading([window(1)])], [reading([window(2)])]).map(\.front.percent) == [2], "as old: the last word counts")
    }

    @Test func eachOwnerHasItsOwn() {
        #expect(lines([reading([window(10)]), reading([window(20)], of: "Claude", "work")], [reading([window(30)], of: "Codex")]).count == 3)
    }

    @Test func aWindowThatHasStartedAnewIsNotShown() {
        let readings = [reading([window(95, in: 1), window(20, 10_080, in: 60)])]
        #expect(lines(readings).first?.front.percent == 95)
        #expect(lines(readings, at: 0.999).first?.front.percent == 95)
        #expect(lines(readings, at: 1).first?.front.percent == 20 && lines(readings, at: 1).first?.short == nil)
        #expect(lines([reading([window(95, in: 1)])], at: 1).isEmpty)
        #expect(lines([reading([window(95, in: -1)])]).isEmpty && lines([reading([])]).isEmpty)
    }

    @Test func aFigureDoesNotStandForEver() {
        let readings = [reading([window(20, 10_080, in: 60)], ago: 1)]
        #expect(lines(readings, at: 3.9).count == 1 && lines(readings, at: 4).isEmpty)
        #expect(lines([reading([window(20, 10_080, in: 60)], ago: nil)], at: 4.9).count == 1)
        #expect(lines([reading([window(20, 10_080, in: 60)], ago: nil)], at: 5).isEmpty)
        #expect(lines([reading([window(20, 10_080, in: 60)], ago: 6)]).isEmpty, "too old when it came")
        #expect(lines([reading([window(20)], ago: -3)]).first?.asOf == now, "nothing is told ahead of time")
    }

    @Test func whatIsOverMakesWayForWhatIsWithoutAnAge() {
        var book = LimitBook()
        book.hear([reading([window(95, in: 1)])], at: now)
        book.hear([reading([window(5, in: 6)], ago: nil)], at: now + 2 * hour)
        #expect(book.lines(at: now + 2 * hour).map(\.front.percent) == [5])
        book.hear([reading([window(95, in: 1)])], at: now + 2 * hour)
        #expect(book.lines(at: now + 2 * hour).map(\.front.percent) == [5], "and is not taken back")
    }

    @Test func knowsWhenItWillSaySomethingElse() {
        var book = LimitBook()
        #expect(book.nextChange(after: now) == nil)
        book.hear([reading([window(95, in: 1), window(20, 10_080, in: 60)]), reading([window(1, in: 3)], of: "Codex")], at: now)
        #expect(book.nextChange(after: now) == now + hour)
        #expect(book.nextChange(after: now + hour) == now + 3 * hour)
        #expect(book.nextChange(after: now + 3 * hour) == now + 5 * hour, "the figure is too old then")
        #expect(book.nextChange(after: now + 5 * hour) == nil)
        #expect(!book.hasReset(since: now, by: now + 0.5 * hour) && book.hasReset(since: now, by: now + hour))
        #expect(!book.hasReset(since: now + hour, by: now + 2 * hour))
    }
}

struct LimitSurveyTests {
    private struct Source: LimitSource {
        let all: [LimitQuestion]
        func questions() -> [LimitQuestion] { all }
    }

    private final class Counter: Sendable {
        private let state = Mutex((running: 0, most: 0, begun: 0))
        var most: Int { state.withLock { $0.most } }
        var begun: Int { state.withLock { $0.begun } }
        func question(_ percent: Double, takes time: Duration = .milliseconds(30)) -> LimitQuestion {
            LimitQuestion(of: LimitOwner(agent: "Agent \(percent)")) { [self] in
                state.withLock { $0.running += 1; $0.begun += 1; $0.most = max($0.most, $0.running) }
                try? await Task.sleep(for: time)
                state.withLock { $0.running -= 1 }
                return .told([reading([window(percent)])])
            }
        }
    }

    @Test func asksEverySourceThreeProgramsAtATime() async {
        let counter = Counter()
        let survey = LimitSurvey([Source(all: (0..<4).map { counter.question(Double($0)) }), Source(all: []), Source(all: (4..<7).map { counter.question(Double($0)) })])
        let questions = await survey.questions()
        var heard: [Int] = []
        await survey.ask(questions) { heard += $1.readings.flatMap(\.windows).map(\.percent) }
        #expect(heard.sorted() == Array(0..<7) && counter.most == 3)
        await survey.ask([]) { _, _ in Issue.record("there was nothing to ask") }
        #expect(await LimitSurvey([]).questions().isEmpty)
    }

    @Test func afterACancellationNothingMoreIsAsked() async {
        let counter = Counter()
        let asking = Task { await LimitSurvey([]).ask((0..<9).map { counter.question(Double($0), takes: .seconds(30)) }) { _, _ in } }
        while counter.begun < 3 { await Task.yield() }
        asking.cancel()
        await asking.value
        #expect(counter.begun == 3)
    }
}

struct LimitNameTests {
    @Test func namesFromOutsideStandOnOneLineWithAllTheirSigns() {
        #expect(LimitOwner(agent: "Claude", profile: "a\u{202E}b\nc").profile == "a⟨U+202E⟩b⟨U+000A⟩c")
        #expect(LimitOwner(agent: "Claude", profile: "work").profile == "work" && LimitOwner(agent: "Claude").profile == nil)
        #expect(LimitWindow(minutes: 300, models: "x\u{200B}", percent: 1, resets: nil)?.models == "x⟨U+200B⟩")
        #expect(LimitWindow(minutes: 300, percent: 1, resets: nil)?.models == nil)
    }
}
