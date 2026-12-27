import Foundation
import Limits
import Programs

/// Antigravity's limits, asked of `agy usage`, which signs in on its own. It has one login for the whole Mac.
public struct AntigravityLimitSource: LimitSource {
    private let programs: LocalPrograms
    private let limit: Duration

    /// It takes two or three seconds.
    public init(programs: LocalPrograms = LocalPrograms(), limit: Duration = .seconds(15)) {
        self.programs = programs
        self.limit = limit
    }

    /// Nothing for someone who has never used it: starting it would leave its folder behind.
    public func questions() -> [LimitQuestion] {
        guard let agy = programs.find("agy"),
              FileManager.default.fileExists(atPath: programs.home.appending(path: ".gemini/antigravity-cli").path) else { return [] }
        return [LimitQuestion { await ask(agy) }]
    }

    private func ask(_ agy: URL) async -> [LimitReading] {
        // It would keep a log of each time otherwise.
        let call = ProgramCall(agy, ["--log-file=/dev/null", "usage", "--json"], environment: programs.environment(for: agy), within: limit)
        guard let printed = await call.answer() else { return [] }
        let windows = QuotaAnswer.windows(in: printed)
        return windows.isEmpty ? [] : [LimitReading(owner: LimitOwner(agent: "Antigravity"), windows: windows, asOf: .now)]
    }
}
