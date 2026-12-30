import Core
import Foundation
import Limits
import LimitsFeature
import Observation

/// The limits as their module has them now, for the sessions that one has stopped. The module is made anew each time it is turned on.
@MainActor @Observable
final class KnownLimits {
    weak var limits: LimitsStore?

    /// When the session can go on, `nil` where nobody knows. With a server's login it is not known whose limits these are.
    func end(for session: Session) -> Date? {
        guard session.id.source.computer == nil else { return nil }
        return limits?.end(ofUsedUp: LimitOwner(agent: session.id.source.name, profile: session.profile))
    }
}
