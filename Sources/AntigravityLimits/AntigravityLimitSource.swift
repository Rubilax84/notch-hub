import Foundation
import Limits
import Programs

/// Antigravity's limits, asked of `agy usage`, which signs in on its own. It has one login for the whole Mac.
public struct AntigravityLimitSource: LimitSource {
    private static let owner = LimitOwner(agent: "Antigravity")

    private let programs: LocalPrograms
    private let limit: Duration

    /// It takes two or three seconds.
    public init(programs: LocalPrograms = LocalPrograms(), limit: Duration = .seconds(15)) {
        self.programs = programs
        self.limit = limit
    }

    /// Nothing for someone who does not use it: starting it would leave its folder behind, and nobody wants to know.
    /// It writes each conversation into a file of its own; to be asked for the limits leaves none.
    public func questions() -> [LimitQuestion] {
        guard let agy = programs.find("agy"), RecentUse.wrote(in: programs.home.appending(path: ".gemini/antigravity-cli/conversations")) else { return [] }
        return [LimitQuestion(of: Self.owner) { await ask(agy) }]
    }

    private func ask(_ agy: URL) async -> LimitAnswer {
        // It would keep a log of each time otherwise.
        let call = ProgramCall(agy, ["--log-file=/dev/null", "usage", "--json"], environment: programs.environment(for: agy), within: limit)
        guard let printed = await call.answer(), let windows = QuotaAnswer.windows(in: printed) else { return .silent }
        return .told(windows.isEmpty ? [] : [LimitReading(owner: Self.owner, windows: windows, asOf: .now)])
    }
}
