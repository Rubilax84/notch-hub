import Core
import Foundation

extension TurnStop {
    /// What the hook for Claude's `StopFailure` has left of it, here (`Sources/ClaudeHook/StopWord.swift`) and on a server (`helper/src/stop.rs`):
    /// whose turn it was, and Claude's word for the error. Only a word of our own list is ever shown.
    /// Or that for `Interrupt` (`InterruptWord.swift`, `helper/src/interrupt.rs`): whose it was, and whether the user has broken it off. `nil` for anything else.
    public init?(claude notice: ClaudeNotice, of source: AgentSource = .claude, at moment: Date = .now) {
        if let session = notice.session("session_id") {
            self.init(session: SessionID(source: source, value: session), moment: moment, cause: StopCause(claude: notice.text("error")))
        } else if let session = notice.session("interrupted_in") {
            self.init(session: SessionID(source: source, value: session), moment: moment, cause: .interrupted, isByUser: notice.text("by") == "user")
        } else { return nil }
    }
}

private extension StopCause {
    /// A used-up limit and too many requests at once have the same word: which of them it was is not told.
    init(claude word: String?) {
        self = switch word {
        case "rate_limit": .tooManyRequests
        case "billing_error", "account_on_hold": .billing
        case "authentication_failed", "oauth_org_not_allowed", "cloud_credential_error": .signIn
        default: .other
        }
    }
}
