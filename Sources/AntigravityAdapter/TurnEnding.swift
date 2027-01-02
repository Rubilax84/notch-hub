import Core
import Foundation

/// How the last turn of a conversation ended, from `conversations/<id>.db` of Antigravity CLI 1.6. Undocumented.
/// The CLI writes the reason 0.1 to 0.5 s before its list says that the turn is over (1.6.7).
struct TurnEnding {
    /// `EXECUTOR_TERMINATION_REASON_ERROR`. Messages of errors stand among the steps of a turn that goes on as well, one for each try.
    private static let byError: UInt64 = 1
    /// `CORTEX_STEP_TYPE_ERROR_MESSAGE`
    private static let errorMessage = 17

    let file: URL

    /// Why it was stopped, `nil` for one that came to its end or that the user has ended.
    func stop() throws(OwnDatabase.Trouble) -> StopCause? {
        try OwnDatabase(file: file).read { (database) throws(OwnDatabase.Failure) in
            // The reason is the first field. What follows is of no use here, and holds what was said.
            let reason = try database.first("SELECT substr(data, 1, 16) FROM executor_metadata ORDER BY idx DESC LIMIT 1") { WireFields($0.bytes(0)).number(1) }
            guard reason == Self.byError else { return nil }
            let code = try database.first("SELECT step_type, step_payload FROM steps ORDER BY idx DESC LIMIT 1") { step in
                step.number(0) == Self.errorMessage ? WireFields(step.bytes(1)).message(24)?.message(3)?.number(7) : nil
            }
            return StopCause(answer: code ?? nil)
        }
    }
}

private extension StopCause {
    /// By the number that the service has answered with. Its words are never read.
    init(answer code: UInt64?) {
        self = switch code {
        case 429: .tooManyRequests
        case 402: .billing
        case 401: .signIn
        default: .other
        }
    }
}
