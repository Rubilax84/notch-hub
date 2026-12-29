import Foundation
import IOKit.pwr_mgt
import KeepAwake

/// Asks macOS not to sleep for want of a user, as `caffeinate -i` does. The display may go dark, and closing the lid or "Sleep" in the Apple menu
/// still puts the Mac to sleep. macOS forgets the request when the process that made it is gone, however that ended.
public struct MacSleepBlocker: SleepBlocker {
    public init() {}

    public func block(_ reason: String) -> (any SleepBlock)? { Assertion(reason) }
}

private final class Assertion: SleepBlock {
    private let id: IOPMAssertionID

    init?(_ reason: String) {
        var id = IOPMAssertionID(kIOPMNullAssertionID)
        let answer = IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleSystemSleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), reason as CFString, &id)
        guard answer == kIOReturnSuccess else { return nil }
        self.id = id
    }

    deinit { IOPMAssertionRelease(id) }
}
