import Foundation
import Limits
import Programs

/// Claude's limits, asked of Claude Code itself with `/usage`: no model is called, and it costs nothing.
///
/// It signs in on its own; its login is never looked at here. It runs without the person's hooks, servers and skills, with no tool,
/// and keeps no session. While it runs it writes a session file like any other, which the list of sessions leaves out.
public struct ClaudeLimitSource: LimitSource {
    /// A login of Claude's, and the folder where it keeps what belongs to it.
    public struct Profile: Sendable {
        let folder: URL
        let name: String?

        /// `name` is `nil` for the usual one.
        public init(folder: URL, name: String?) {
            self.folder = folder
            self.name = name
        }
    }

    private static let arguments = ["-p", "/usage", "--output-format", "json", "--no-session-persistence", "--safe-mode", "--tools", ""]
    /// What the person has switched off stays off. With the last one Claude repeats what it was told before, which has its date.
    private static let switches = ["DISABLE_TELEMETRY", "DO_NOT_TRACK", "DISABLE_ERROR_REPORTING", "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC"]

    private let profiles: @Sendable () -> [Profile]
    private let programs: LocalPrograms
    private let limit: Duration

    /// It takes two to ten seconds, for it also reads its own transcripts of the last days.
    public init(profiles: @escaping @Sendable () -> [Profile], programs: LocalPrograms = LocalPrograms(), limit: Duration = .seconds(30)) {
        self.profiles = profiles
        self.programs = programs
        self.limit = limit
    }

    public func questions() -> [LimitQuestion] {
        guard let claude = programs.find("claude") else { return [] }
        return profiles().filter { AccountFile(of: $0, home: programs.home)?.isSignedIn == true }.map { profile in
            LimitQuestion { await ask(claude, of: profile) }
        }
    }

    private func ask(_ claude: URL, of profile: Profile) async -> [LimitReading] {
        var environment = programs.environment(for: claude, keeping: Self.switches)
        environment["TZ"] = "UTC"
        environment["DISABLE_AUTOUPDATER"] = "1"
        // Claude finds the usual login only where it is told of no folder, and any other by the very path it was made with.
        if profile.name != nil { environment["CLAUDE_CONFIG_DIR"] = profile.folder.path }
        let call = ProgramCall(claude, Self.arguments, environment: environment, within: limit)
        guard let printed = await call.answer(), let answer = try? JSONDecoder().decode(Answer.self, from: printed), !answer.is_error
        else { return [] }
        let windows = UsageText(answer.result, now: .now).windows
        guard !windows.isEmpty else { return [] }
        let asOf = AccountFile(of: profile, home: programs.home)?.fetched ?? .now
        return [LimitReading(owner: LimitOwner(agent: "Claude", profile: profile.name), windows: windows, asOf: asOf)]
    }

    private struct Answer: Decodable {
        let is_error: Bool
        let result: String
    }
}
