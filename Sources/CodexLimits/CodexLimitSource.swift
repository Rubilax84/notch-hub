import CodexProgram
import Foundation
import Limits
import Programs

/// Codex's limits, asked of its own app server. It answers from OpenAI within half a second and with both windows,
/// while its session files are as old as the last session and may lack one.
public struct CodexLimitSource: LimitSource {
    /// The server ends as soon as there is no more to read for it, also before it has answered. So it is ended from here.
    private static let conversation = """
        {"id":1,"method":"initialize","params":{"clientInfo":{"name":"notch_hub","version":"1"}}}
        {"method":"initialized"}
        {"id":2,"method":"account/rateLimits/read"}

        """

    private static let owner = LimitOwner(agent: "Codex")

    private let programs: LocalPrograms
    private let limit: Duration

    public init(programs: LocalPrograms = LocalPrograms(), limit: Duration = .seconds(15)) {
        self.programs = programs
        self.limit = limit
    }

    /// Nothing for someone who does not use it: starting it would leave its folder behind, and nobody wants to know.
    public func questions() -> [LimitQuestion] {
        guard let codex = programs.find("codex"), CodexFolder(home: programs.home).isInUse else { return [] }
        return [LimitQuestion(of: Self.owner) { await ask(codex) }]
    }

    private func ask(_ codex: URL) async -> LimitAnswer {
        let call = ProgramCall(
            codex, ["app-server"], environment: programs.environment(for: codex), input: Data(Self.conversation.utf8), within: limit,
            until: { RateLimitsReply(in: $0) != nil }
        )
        guard let printed = await call.answer(), let windows = RateLimitsReply(in: printed)?.windows else { return .silent }
        return .told(windows.isEmpty ? [] : [LimitReading(owner: Self.owner, windows: windows, asOf: .now)])
    }
}
