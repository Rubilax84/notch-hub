import ClaudeProgram
import Foundation
import Limits
import Programs

/// Claude's limits, asked of Claude Code itself with `/usage`: no model is called, and it costs nothing.
///
/// It runs without the person's hooks, servers and skills, with no tool,
/// and keeps no session. While it runs it writes a session file like any other, which the list of sessions leaves out.
public struct ClaudeLimitSource: LimitSource {
    private static let arguments = ["-p", "/usage", "--output-format", "json", "--no-session-persistence", "--safe-mode", "--tools", ""]

    private let profiles: @Sendable () -> [ClaudeProfile]
    private let programs: LocalPrograms
    private let limit: Duration

    /// It takes two to ten seconds, for it also reads its own transcripts of the last days.
    public init(profiles: @escaping @Sendable () -> [ClaudeProfile], programs: LocalPrograms = LocalPrograms(), limit: Duration = .seconds(30)) {
        self.profiles = profiles
        self.programs = programs
        self.limit = limit
    }

    public func questions() -> [LimitQuestion] {
        guard let claude = ClaudeProgram(programs) else { return [] }
        return profiles().filter { AccountFile(of: $0)?.isSignedIn == true && $0.isInUse }.map { profile in
            LimitQuestion(of: Self.owner(profile)) { await ask(claude, of: profile) }
        }
    }

    private func ask(_ claude: ClaudeProgram, of profile: ClaudeProfile) async -> LimitAnswer {
        let call = claude.call(Self.arguments, for: profile, with: ["TZ": "UTC"], within: limit)
        guard let printed = await call.answer(), let answer = try? JSONDecoder().decode(Answer.self, from: printed), !answer.is_error
        else { return .silent }
        let windows = UsageText(answer.result, now: .now).windows
        guard !windows.isEmpty else { return .silent }
        // Where the person has switched off what is not needed, Claude repeats what it was told before, which has its date.
        let asOf = AccountFile(of: profile)?.fetched ?? .now
        return .told([LimitReading(owner: Self.owner(profile), windows: windows, asOf: asOf)])
    }

    private static func owner(_ profile: ClaudeProfile) -> LimitOwner { LimitOwner(agent: "Claude", profile: profile.name) }

    private struct Answer: Decodable {
        let is_error: Bool
        let result: String
    }
}
