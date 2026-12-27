import AntigravityLimits
import ClaudeAdapter
import ClaudeLimits
import CodexLimits
import HubKit
import Limits
import LimitsFeature

extension HubModule {
    /// The limits of every agent that can be asked on this Mac. One that is not there is one source less.
    static func limits() -> HubModule {
        let folders = ClaudeConfigFolders()
        let claude = ClaudeLimitSource {
            folders.all().map { ClaudeLimitSource.Profile(folder: $0, name: folders.profile(of: $0.path)) }
        }
        let changes = ModuleChanges()
        let survey = LimitSurvey([claude, CodexLimitSource(), AntigravityLimitSource()])
        return .limits(LimitsStore(survey: survey) { changes.tell() }, changes: changes)
    }
}
