@testable import AntigravityLimits
@testable import CodexLimits
import Foundation
import Limits
import Testing
import TestSupport

private func ask(_ source: some LimitSource) async -> [LimitReading] {
    var all: [LimitReading] = []
    for question in source.questions() { all += await question.ask().readings }
    return all
}

private func answers(_ source: some LimitSource) async -> [LimitAnswer] {
    var all: [LimitAnswer] = []
    for question in source.questions() { all.append(await question.ask()) }
    return all
}

private func at(_ seconds: Double) -> Date { Date(timeIntervalSince1970: seconds) }

@Suite(.timeLimit(.minutes(1)))
struct CodexLimitSourceTests {
    private let home: FakeHome
    init() throws {
        home = try FakeHome()
        try home.useCodex()
    }

    private static let snapshot = #"{"limitId":"codex","limitName":null,"primary":{"usedPercent":12,"windowDurationMins":300,"resetsAt":1798404000},"secondary":{"usedPercent":34,"windowDurationMins":10080,"resetsAt":1798542000}}"#
    private static let noise = #"{"id":1,"result":{"userAgent":"x"}}"# + "\n" + #"{"method":"account/updated","params":{}}"#

    private func reply(_ result: String) -> String { #"{"id":2,"result":\#(result)}"# }
    private func windows(_ printed: String) -> [LimitWindow]? { RateLimitsReply(in: Data(printed.utf8))?.windows }

    /// As the real one: it answers only after all three messages, goes on, and ends without an answer when nobody is there any more.
    private func server(_ answer: String) -> String {
        #"read a; read b; read c; echo "$*|$a|$b|$c" > "$HOME/seen"; "# + printing(Self.noise + "\n" + answer) + "\ncat > /dev/null"
    }

    @Test func asksItsServerAndEndsIt() async throws {
        try home.program("codex", server(reply(#"{"rateLimits":\#(Self.snapshot)}"#)))
        let began = ContinuousClock.now
        let readings = await ask(CodexLimitSource(programs: home.programs()))
        #expect(readings.map(\.owner) == [LimitOwner(agent: "Codex")] && began.duration(to: .now) < .seconds(10))
        #expect(readings.first?.windows == [
            LimitWindow(minutes: 300, percent: 12, resets: at(1_798_404_000))!, LimitWindow(minutes: 10_080, percent: 34, resets: at(1_798_542_000))!,
        ])
        let asOf = try #require(readings.first?.asOf)
        #expect(abs(asOf.timeIntervalSinceNow) < 30)
        let seen = try #require(home.read("seen")).split(separator: "|")
        #expect(seen.first == "app-server" && seen[1].contains(#""initialize""#) && seen[2].contains(#""initialized""#) && seen[3].contains("account/rateLimits/read"))
    }

    @Test func oneThatFailsHangsOrIsNotThereTellsNothing() async throws {
        let source = CodexLimitSource(programs: home.programs(), limit: .milliseconds(500))
        #expect(source.questions().isEmpty)
        for script in [server(#"{"error":{"code":-32603,"message":"failed to fetch"},"id":2}"#), server(#"{"error":{},"id":2}"#), "exit 1", "cat > /dev/null", server("junk"), server(reply("{}"))] {
            try home.program("codex", script)
            #expect(await answers(source) == [.silent], "\(script)")
        }
    }

    @Test(arguments: [#"{"error":{"code":-32600,"message":"authentication required"},"id":2}"#, #"{"id":2,"result":{"rateLimits":{}}}"#])
    func toHaveNoLimitsIsAnAnswer(said: String) async throws {
        try home.program("codex", server(said))
        #expect(await answers(CodexLimitSource(programs: home.programs())) == [.told([])])
    }

    @Test func onlyWhoeverWorksWithItIsAsked() throws {
        try home.program("codex", "touch $HOME/started")
        let source = CodexLimitSource(programs: home.programs())
        #expect(source.questions().count == 1)
        try FileManager.default.removeItem(at: home.folder.file(".codex/sessions"))
        #expect(source.questions().isEmpty)
        try home.useCodex(32)
        #expect(source.questions().isEmpty, "not for a month")
        try FileManager.default.removeItem(at: home.folder.file(".codex"))
        #expect(source.questions().isEmpty && home.read("started") == nil)
    }

    @Test func theAnswerIsFoundOnlyWhenItIsWhole() {
        let answer = reply(#"{"rateLimits":\#(Self.snapshot)}"#)
        #expect(windows("") == nil && windows(Self.noise + "\n") == nil && windows(Self.noise + "\n" + answer) == nil)
        #expect(windows(Self.noise + "\n" + answer + "\n")?.count == 2)
        #expect(windows(#"{"id":2,"method":"item/requestApproval"}"# + "\n") == nil, "a question of the server's own has an id too")
        #expect(windows(#"{"id":"2"}"# + "\n") == nil)
        #expect(RateLimitsReply(in: Data((reply("{}") + "\n").utf8)) != nil && windows(reply("{}") + "\n") == nil, "it has answered, and nothing we understand")
    }

    @Test func everyLimitIsTakenWithItsModels() {
        let other = Self.snapshot.replacing(#""limitName":null"#, with: #""limitName":"Spark""#)
        let all = windows(reply(#"{"rateLimits":\#(Self.snapshot),"rateLimitsByLimitId":{"codex":\#(Self.snapshot),"spark":\#(other),"z":\#(Self.snapshot)}}"#) + "\n")
        #expect(all?.map(\.models) == [nil, nil, "Spark", "Spark", "z", "z"])
        for older in ["null", "{}"] {
            #expect(windows(reply(#"{"rateLimits":\#(Self.snapshot),"rateLimitsByLimitId":\#(older)}"#) + "\n")?.map(\.models) == [nil, nil])
        }
        let bare = windows(reply(#"{"rateLimits":{"primary":{"usedPercent":5,"windowDurationMins":60},"secondary":{"usedPercent":5}}}"#) + "\n")
        #expect(bare == [LimitWindow(minutes: 60, percent: 5, resets: nil)!], "one of no known length is left out")
    }
}

@Suite(.timeLimit(.minutes(1)))
struct AntigravityLimitSourceTests {
    private let home: FakeHome
    init() throws {
        home = try FakeHome()
        try home.make(".gemini/antigravity-cli/conversations")
        try home.write(".gemini/antigravity-cli/conversations/a.db", "")
    }

    private static let said = """
        {"status":"SUCCESS","command":{"data":{"groups":[
          {"name":"Gemini Models","buckets":[
            {"window":"weekly","remaining_fraction":0.0097,"reset_time":"2026-12-29T11:00:00Z"},
            {"window":"5h","remaining_fraction":0.75,"reset_time":"2026-12-27T20:40:00Z"}]},
          {"name":"Claude and GPT models","buckets":[
            {"window":"5h","remaining_fraction":1},{"window":"weekly","remaining_fraction":0,"reset_time":"1970-01-01T00:00:00Z"},
            {"window":"daily","remaining_fraction":0.5},{"remaining_fraction":0.5},{"window":"5h"},{"window":"5h","remaining_fraction":1.5},{"window":"5h","remaining_fraction":-1}]},
          {"name":"Empty"}]}}}
        """

    @Test func tellsEachGroupsWindowsAsSharesUsed() async throws {
        try home.program("agy", #"echo "$*" > "$HOME/seen"; "# + printing(Self.said))
        let reading = try #require(await ask(AntigravityLimitSource(programs: home.programs())).first)
        let asOf = try #require(reading.asOf)
        #expect(reading.owner == LimitOwner(agent: "Antigravity") && abs(asOf.timeIntervalSinceNow) < 30)
        #expect(reading.windows == [
            LimitWindow(minutes: 10_080, models: "Gemini", percent: 99, resets: at(1_798_542_000))!, LimitWindow(minutes: 300, models: "Gemini", percent: 25, resets: at(1_798_404_000))!,
            LimitWindow(minutes: 300, models: "Claude and GPT", percent: 0, resets: nil)!, LimitWindow(minutes: 10_080, models: "Claude and GPT", percent: 100, resets: nil)!,
        ])
        #expect(home.read("seen") == "--log-file=/dev/null usage --json\n")
    }

    @Test func oneThatFailsHangsOrIsNotThereTellsNothing() async throws {
        let source = AntigravityLimitSource(programs: home.programs(), limit: .milliseconds(500))
        #expect(source.questions().isEmpty)
        let strange = #"{"command":{"data":{"groups":[{"name":"Gemini Models","buckets":[{"window":"soon"}]}]}}}"#
        for script in ["echo 'Please sign in'; exit 1", printing(Self.said) + "\nexit 1", "sleep 60", printing("not signed in"), printing(#"{"status":"ERROR"}"#), printing(strange)] {
            try home.program("agy", script)
            #expect(await answers(source) == [.silent], "\(script)")
        }
    }

    @Test(arguments: [#"{"command":{"data":{"groups":[]}}}"#, #"{"command":{"data":{"groups":[{"name":"Gemini Models"},{"name":"Other","buckets":[]}]}}}"#])
    func toHaveNoLimitsIsAnAnswer(said: String) async throws {
        try home.program("agy", printing(said))
        #expect(await answers(AntigravityLimitSource(programs: home.programs())) == [.told([])])
    }

    @Test func onlyWhoeverWorksWithItIsAsked() throws {
        try home.program("agy", "touch $HOME/started")
        let source = AntigravityLimitSource(programs: home.programs())
        #expect(source.questions().count == 1)
        try home.setAge(".gemini/antigravity-cli/conversations/a.db", days: 31)
        #expect(source.questions().isEmpty, "not for a month")
        try FileManager.default.removeItem(at: home.folder.file(".gemini"))
        #expect(source.questions().isEmpty && home.read("started") == nil)
    }
}
