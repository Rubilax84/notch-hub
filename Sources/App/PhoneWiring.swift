import Foundation
import PhoneRelay
import Presence

extension PhoneDesk {
    /// `nil` in an app that was built without the address of the relay: then nothing says a word of it.
    convenience init?(_ choices: PhoneChoices, in app: Bundle = .main) {
        guard let relay = PhoneRelay(of: app) else { return nil }
        self.init(choices, relay, LinkFile(), MacPresence())
    }
}
