@testable import ClaudeLimits
import ClaudeProgram
import Foundation
import Limits
import Testing
import TestSupport

private let now = Date(timeIntervalSince1970: 1_798_391_700) // 2026-12-27 17:15 UTC
private func at(_ text: String) -> Date { try! Date(text, strategy: .iso8601) }

/// The figures are invented, the wording is Claude Code's, 2.1.358.
private let printed = """
    You are currently using your subscription to power your Claude Code usage

    Current session: 12% used · 1h 35m of 5h · resets Dec 27 at 8:40pm (UTC)
    Current week (all models): 34% used · day 6 of 7 · resets Dec 29 at 11am (UTC)
    Current week (Fable): 56% used · resets Dec 29 at 11am (UTC)

    What's contributing to your usage?
    Last 24h · 100 requests · 3 sessions
      78%  Start fresh when you switch tasks · run /clear
    """

struct UsageTextTests {
    private func windows(_ text: String) -> [LimitWindow] { UsageText(text, now: now).windows }

    @Test func readsTheWindowsFromAmongWhatElseIsPrinted() {
        let session = LimitWindow(minutes: 300, percent: 12, resets: at("2026-12-27T20:40:00Z"))
        let week = LimitWindow(minutes: 10_080, percent: 34, resets: at("2026-12-29T11:00:00Z"))
        let fable = LimitWindow(minutes: 10_080, models: "Fable", percent: 56, resets: at("2026-12-29T11:00:00Z"))
        #expect(windows(printed) == [session, week, fable])
        #expect(windows(printed.replacing("\n", with: "\r\n")) == [session, week, fable])
        #expect(windows(printed.split(separator: "\n").filter { !$0.contains("Fable") }.joined(separator: "\n")) == [session, week])
    }

    private func without(_ lines: String...) -> [LimitWindow] {
        windows(printed.split(separator: "\n").filter { line in !lines.contains { line.hasPrefix($0) } }.joined(separator: "\n"))
    }

    /// As it is five hours after the last word to Claude, and at the start of a week.
    @Test func aWindowThatHasNotBegunHidesNoOther() {
        #expect(without("Current session").map(\.percent) == [34, 56])
        #expect(without("Current week (all").map(\.percent) == [12, 56])
        #expect(without("Current session", "Current week (all").isEmpty, "the week of one model is not the account's")
    }

    @Test func whatIsNotUnderstoodOrToldTwiceIsNone() {
        #expect(windows(printed.replacing("Current session:", with: "Current session (new):")).isEmpty)
        #expect(windows(printed.replacing("34% used", with: "34% left")).isEmpty)
        let lines = printed.split(separator: "\n")
        for line in ["Current session", "Current week (all"] { #expect(windows(printed + "\n" + lines.first { $0.hasPrefix(line) }!).isEmpty) }
        #expect(windows(printed + "\n" + printed).isEmpty)
        #expect(windows(printed + "\nCurrent week (Fable): 1% used").map(\.models) == [nil, nil], "that week alone is in doubt")
        #expect(windows(printed + "\nCurrent week (Opus): 1% used").map(\.models) == [nil, nil, "Fable", "Opus"])
        #expect(windows(printed + "\nCurrent week (Opus): soon").count == 3)
        #expect(windows("Usage:   0 input, 0 output").isEmpty && windows("").isEmpty)
    }

    @Test(arguments: ["", "% used", "12%", "12% left", "-3% used", "<1% used", "1.5% used", "12 % used", "99999999999999999999% used"])
    func aShareIsWholeDigits(share: String) {
        #expect(windows(printed.replacing("12% used", with: share)).isEmpty)
        #expect(windows(printed.replacing("12% used", with: "130% used")).first?.percent == 100)
    }

    @Test(arguments: ["", " · resets soon", " · resets Dec 27 at 8pm (Europe/Kiev)"])
    func aResetThatIsNotUnderstoodLeavesTheShare(rest: String) {
        let first = windows("Current session: 7% used\(rest)\nCurrent week (all models): 1% used").first
        #expect(first?.percent == 7 && first?.resets == nil)
    }
}

struct ResetTextTests {
    private func read(_ text: String, minutes: Int = LimitWindow.week, at now: Date = now) -> Date? { ResetText(text, minutes: minutes, now: now)?.date }

    @Test(arguments: [
        ("Dec 29 at 11am (UTC)", "2026-12-29T11:00:00Z"), ("Dec 29, 11:05am (UTC)", "2026-12-29T11:05:00Z"),
        ("Dec 28 at 12am (UTC)", "2026-12-28T00:00:00Z"), ("Dec 28 at 12:30pm (UTC)", "2026-12-28T12:30:00Z"),
        ("Jan 2, 2027 at 1pm (UTC)", "2027-01-02T13:00:00Z"), ("Jan 2, 2027, 1pm (UTC)", "2027-01-02T13:00:00Z"), ("Jan 2 at 1pm (UTC)", "2027-01-02T13:00:00Z"),
    ])
    func readsAMoment(text: String, date: String) { #expect(read(text) == at(date)) }

    @Test(arguments: [
        "Dec 29 at 11am", "Dec 29 at 11am (Europe/Kiev)", "Dec 29 (UTC)", "11am (UTC)", "Dec 29 at 11 (UTC)", "Dec 29 at 23:00 (UTC)",
        "Dec 29 at 0am (UTC)", "Dec 29 at 13pm (UTC)", "Dec 29 at 11:60am (UTC)", "Dec 29 at 11:am (UTC)", "Dec at 11am (UTC)",
        "December 29 at 11am (UTC)", "29 Dec at 11am (UTC)", "Dec 32 at 11am (UTC)", "Dec 0 at 11am (UTC)", "Foo 29 at 11am (UTC)", "Jan 2, 2026 at 1pm (UTC)",
    ])
    func nothingElseIsOne(text: String) { #expect(read(text) == nil) }

    @Test func theYearIsTheOneThatBringsItNear() {
        let after = at("2027-01-01T00:01:00Z")
        #expect(read("Dec 31 at 11:59pm (UTC)", at: after) == at("2026-12-31T23:59:00Z"))
        #expect(read("Feb 29 at 1pm (UTC)", at: at("2028-02-28T12:00:00Z")) == at("2028-02-29T13:00:00Z"))
        #expect(read("Feb 29 at 1pm (UTC)", at: at("2027-02-27T12:00:00Z")) == nil)
    }

    @Test func aMomentThatNoWindowSoLongCanHaveIsNotBelieved() {
        #expect(read("Dec 28 at 10pm (UTC)", minutes: 300) != nil && read("Dec 28 at 11pm (UTC)", minutes: 300) == nil)
        #expect(read("Jan 4 at 5pm (UTC)") != nil && read("Jan 4 at 6pm (UTC)") == nil)
        #expect(read("Dec 26 at 6pm (UTC)") != nil && read("Dec 26 at 5pm (UTC)") == nil)
    }
}

@Suite(.timeLimit(.minutes(1)))
struct ClaudeLimitSourceTests {
    private let home: FakeHome
    private static let account = #"{"oauthAccount":{"emailAddress":"a@example.com"}}"#
    /// With resets that are never too far from now.
    private static let result = #"{"type":"result","is_error":false,"result":"Current session: 12% used\nCurrent week (all models): 34% used"}"#

    init() throws {
        home = try FakeHome()
        try home.make(".claude-work")
        try home.write(".claude-work/.claude.json", Self.account)
        try home.write(".claude.json", Self.account)
        try home.make(".claude")
        for folder in [".claude", ".claude-work"] { try home.write("\(folder)/history.jsonl", "") }
    }

    private func readings(_ script: String, profile name: String? = "work", limit: Duration = .seconds(20), environment: [String: String] = [:]) async throws -> [LimitReading] {
        try home.program("claude", script)
        let profile = ClaudeProfile(folder: home.folder.file(name.map { ".claude-\($0)" } ?? ".claude"), name: name)
        var all: [LimitReading] = []
        for question in ClaudeLimitSource(profiles: { [profile] }, programs: home.programs(environment), limit: limit).questions() { all += await question.ask().readings }
        return all
    }

    @Test func isAskedForAProfileWithLittleOfTheEnvironment() async throws {
        let script = #"{ echo "args:$*:"; env; } > "$HOME/seen"; "# + printing(Self.result)
        let work = try await readings(script, environment: ["CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1", "ANTHROPIC_API_KEY": "k", "CLAUDE_CONFIG_DIR": "/x"])
        #expect(work.map(\.owner) == [LimitOwner(agent: "Claude", profile: "work")] && work.first?.windows.map(\.percent) == [12, 34])
        var seen = Set(try #require(home.read("seen")).split(separator: "\n").map(String.init))
        #expect(seen.isSuperset(of: [
            "args:-p /usage --output-format json --no-session-persistence --safe-mode --tools :", "TZ=UTC", "DISABLE_AUTOUPDATER=1",
            "CLAUDE_CONFIG_DIR=\(home.folder.file(".claude-work").path)", "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1",
        ]), "\(seen)")
        #expect(!seen.contains { $0.contains("ANTHROPIC") })

        #expect(try await readings(script, profile: nil).map(\.owner) == [LimitOwner(agent: "Claude")])
        seen = Set(try #require(home.read("seen")).split(separator: "\n").map(String.init))
        #expect(!seen.contains { $0.hasPrefix("CLAUDE_") }, "the usual login is found only where nothing is said, and nothing is switched off by us")
    }

    @Test func anAnswerItHadBeforeIsAsOldAsItSays() async throws {
        func age(_ usage: String?) async throws -> TimeInterval? {
            try home.write(".claude-work/.claude.json", #"{"oauthAccount":{}\#(usage.map { #","cachedUsageUtilization":\#($0)"# } ?? "")}"#)
            return try await readings(printing(Self.result)).first?.asOf.map { Date.now.timeIntervalSince($0) }
        }
        let hourAgo = (Date.now.timeIntervalSince1970 - 3600) * 1000
        let old = try #require(try await age(#"{"fetchedAtMs":\#(hourAgo)}"#))
        #expect(old > 3590 && old < 3660)
        for unsaid in [nil, "null", "{}", #"{"fetchedAtMs":"soon"}"#] {
            let new = try #require(try await age(unsaid))
            #expect(new < 30, "\(String(describing: unsaid))")
        }
    }

    @Test func oneThatFailsHangsOrSaysSomethingElseTellsNothing() async throws {
        #expect(try await readings(printing(Self.result)).count == 1)
        #expect(try await readings(printing(Self.result.replacing("false", with: "true"))).isEmpty)
        #expect(try await readings(printing(Self.result) + "\nexit 1").isEmpty)
        #expect(try await readings("echo \"error: unknown option '--safe-mode'\" >&2; exit 1").isEmpty)
        #expect(try await readings("sleep 60", limit: .milliseconds(300)).isEmpty)
        for other in ["", "{", "[]", #"{"is_error":false}"#, #"{"result":"x"}"#, #"{"is_error":false,"result":"Unknown command: /usage"}"#] {
            #expect(try await readings(printing(other)).isEmpty, "\(other)")
        }
        let profile = ClaudeProfile(folder: home.folder.file(".claude-work"), name: "work"), source = ClaudeLimitSource(profiles: { [profile] }, programs: home.programs())
        for script in ["exit 1", printing(#"{"is_error":false,"result":"Unknown command: /usage"}"#)] {
            try home.program("claude", script)
            #expect(await source.questions().first?.ask() == .silent, "none of it says that there is no limit")
        }
    }

    /// A login that was tried once and never again costs a program at each look otherwise.
    @Test func aLoginThatNobodyWorksWithIsNotAsked() throws {
        try home.program("claude", "touch $HOME/started")
        let profile = ClaudeProfile(folder: home.folder.file(".claude-work"), name: "work"), source = ClaudeLimitSource(profiles: { [profile] }, programs: home.programs())
        #expect(source.questions().count == 1)
        try home.setAge(".claude-work/history.jsonl", days: 31)
        #expect(source.questions().isEmpty)
        try home.make(".claude-work/projects/-a")
        try home.write(".claude-work/projects/-a/notes.txt", "")
        #expect(source.questions().isEmpty, "not a session")
        try home.write(".claude-work/projects/-a/x.jsonl", "")
        #expect(source.questions().count == 1, "written by an app that keeps no history")
        try home.setAge(".claude-work/projects/-a/x.jsonl", days: 29)
        #expect(source.questions().count == 1)
        try FileManager.default.removeItem(at: home.folder.file(".claude-work/history.jsonl"))
        try home.setAge(".claude-work/projects/-a/x.jsonl", days: 31)
        #expect(source.questions().isEmpty && home.read("started") == nil)
    }

    @Test func onlyProfilesWithAnAccountAreAsked() throws {
        let profiles = ["work", "key", "broken", "none"].map { (name: String) in ClaudeProfile(folder: home.folder.file(".claude-\(name)"), name: name) }
        for name in ["key", "broken"] {
            try home.make(".claude-\(name)")
            try home.write(".claude-\(name)/history.jsonl", "")
        }
        try home.write(".claude-key/.claude.json", #"{"oauthAccount":null,"cachedUsageUtilization":{}}"#)
        try home.write(".claude-broken/.claude.json", "{")
        let source = ClaudeLimitSource(profiles: { profiles }, programs: home.programs())
        #expect(source.questions().isEmpty, "there is no Claude")
        try home.program("claude", "touch $HOME/started")
        #expect(source.questions().count == 1)
        #expect(home.read("started") == nil, "to look what can be asked starts nothing")
        let usual = ClaudeLimitSource(profiles: { [.init(folder: home.folder.file(".claude"), name: nil)] }, programs: home.programs())
        #expect(usual.questions().count == 1)
        try home.write(".claude.json", "{}")
        #expect(usual.questions().isEmpty)
    }
}
