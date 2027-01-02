import PhoneWords
import Quarantine

extension StoppedStart {
    /// What the phone is told: whose start it is, and the project. Never what was found, nor where.
    var phone: PhoneFact { .start(of: PhoneFact.Agent(rawValue: agent.lowercased()), in: folder) }
}
