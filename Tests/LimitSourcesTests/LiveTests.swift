import AntigravityLimits
import ClaudeLimits
import ClaudeProgram
import CodexLimits
import Foundation
import Limits
import Testing

/// The real programs of this Mac, to be held against what the agents say themselves: NOTCH_LIVE=1 swift test --filter LiveLimits
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["NOTCH_LIVE"] != nil))
struct LiveLimits {
    @Test func tellWhatTheAgentsTell() async {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let claude = ClaudeLimitSource {
            [.init(folder: home.appending(path: ".claude"), name: nil), .init(folder: home.appending(path: ".claude-work"), name: "work")]
        }
        let sources: [any LimitSource] = [claude, CodexLimitSource(), AntigravityLimitSource()]
        for source in sources {
            let looked = ContinuousClock.now, questions = source.questions()
            print("PRINT", type(of: source), questions.count, "to ask, found in", looked.duration(to: .now))
            for question in questions {
                let began = ContinuousClock.now, answer = await question.ask(), readings = answer.readings
                print("PRINT", type(of: source), began.duration(to: .now), answer == .silent ? "silent" : readings.isEmpty ? "no limits" : "")
                for reading in readings {
                    print("PRINT   ", reading.owner.agent, reading.owner.profile ?? "-", "as of", reading.asOf?.formatted(.iso8601) ?? "unknown")
                    for window in reading.windows { print("PRINT       ", window.minutes, window.models ?? "all", "\(window.percent)%", window.resets?.formatted(.iso8601) ?? "-") }
                }
            }
        }
    }
}
