import CoreServices
import Foundation

/// Carries events to a running app. One that does not run is never started, since it is named by its process.
protocol AppleEvents: Sendable {
    func consent(of processID: Int32, asks: Bool) -> Consent
    /// The answer. It throws when none came in time; an error that the app itself tells is in the answer.
    func send(_ event: NSAppleEventDescriptor, within seconds: Double) throws -> NSAppleEventDescriptor
}

struct MacAppleEvents: AppleEvents {
    func consent(of processID: Int32, asks: Bool) -> Consent {
        let app = NSAppleEventDescriptor(processIdentifier: processID)
        guard let address = app.aeDesc else { return .unknown }
        return withExtendedLifetime(app) { Consent(AEDeterminePermissionToAutomateTarget(address, typeWildCard, typeWildCard, asks)) }
    }

    func send(_ event: NSAppleEventDescriptor, within seconds: Double) throws -> NSAppleEventDescriptor {
        // Only `consent` may bring up the question of macOS, or it would stand there in the middle of a search that has an end.
        let silent = NSAppleEventDescriptor.SendOptions(rawValue: UInt(kAEDoNotPromptForUserConsent))
        return try event.sendEvent(options: [.waitForReply, .neverInteract, silent], timeout: seconds)
    }
}

extension Consent {
    init(_ status: OSStatus) {
        self = switch Int(status) {
        case Int(noErr): .given
        case Int(errAEEventNotPermitted): .refused
        case Int(errAEEventWouldRequireUserConsent): .undecided
        default: .unknown
        }
    }
}
