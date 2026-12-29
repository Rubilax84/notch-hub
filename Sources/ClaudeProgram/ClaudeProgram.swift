import Foundation
import Programs

/// Claude Code as it lies on this Mac, asked for one of its logins. It signs in on its own; its login is never looked at here.
public struct ClaudeProgram: Sendable {
    /// What the person has switched off stays off.
    private static let switches = ["DISABLE_TELEMETRY", "DO_NOT_TRACK", "DISABLE_ERROR_REPORTING", "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC"]

    /// Where its own installer once put it for one person, and only an alias of their shell led to it.
    private static let folder = ".claude/local"

    private let file: URL
    private let programs: LocalPrograms

    /// `nil` when it is not here.
    public init?(_ programs: LocalPrograms) {
        guard let file = programs.find("claude", orIn: Self.folder) else { return nil }
        self.file = file
        self.programs = programs
    }

    /// `settings` go into its environment.
    public func call(_ arguments: [String], for profile: ClaudeProfile, with settings: [String: String] = [:], within limit: Duration) -> ProgramCall {
        var environment = programs.environment(for: file, keeping: Self.switches).merging(settings) { $1 }
        environment["DISABLE_AUTOUPDATER"] = "1"
        // Claude finds the usual login only where it is told of no folder, and any other by the very path it was made with.
        if profile.name != nil { environment["CLAUDE_CONFIG_DIR"] = profile.folder.path }
        return ProgramCall(file, arguments, environment: environment, within: limit)
    }
}
