import AntigravityLimits
import ClaudeLimits
import ClaudeProgram
import CodexLimits
import HubKit
import Limits
import LimitsFeature

extension HubModule {
    /// The limits of every agent that can be asked on this Mac. One that is not there is one source less.
    static func limits(_ known: KnownLimits) -> HubModule {
        let claude = ClaudeLimitSource { ClaudeProfile.all() }
        let changes = ModuleChanges()
        let survey = LimitSurvey([claude, CodexLimitSource(), AntigravityLimitSource()])
        let store = LimitsStore(survey: survey) { changes.tell() }
        known.limits = store
        return .limits(store, changes: changes)
    }
}
