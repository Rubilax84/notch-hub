import CoreGraphics
import Foundation

/// The screen and the input of this Mac. Needs no permission: how long ago the last input was is no secret, what it was is never asked.
@MainActor
public final class MacPresence: PresenceSource {
    /// What the Mac is asked.
    struct Questions {
        var session: @MainActor () -> [String: Any]? = MacSession.current
        /// In seconds, of whatever kind the input was. That of the devices, for a program may make some of its own.
        var idle: @MainActor () -> Double = { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!) }
    }

    private let questions: Questions
    private let center: NotificationCenter
    private let name: Notification.Name
    private var hearing: Hearing?

    public convenience init() { self.init(Questions(), DistributedNotificationCenter.default()) }

    init(_ questions: Questions, _ center: NotificationCenter, name: Notification.Name = MacSession.screenIsLocked) { (self.questions, self.center, self.name) = (questions, center, name) }

    public func absence() -> Absence { Absence(isLocked: MacSession.isLocked(questions.session()), idle: .seconds(max(0, questions.idle()))) }

    public func start(onLock: @escaping @MainActor @Sendable () -> Void) {
        hearing = Hearing(of: name, in: center, onLock)
    }

    public func stop() { hearing = nil }
}

/// Hears of one notice, for as long as it is held. AppKit may keep those of other programs back while the app is not in front, and while the user is
/// away it never is: so it says that this one cannot wait, which only the way with a selector can.
@MainActor
private final class Hearing: NSObject {
    private let act: @MainActor @Sendable () -> Void

    init(of name: Notification.Name, in center: NotificationCenter, _ act: @escaping @MainActor @Sendable () -> Void) {
        self.act = act
        super.init()
        if let everywhere = center as? DistributedNotificationCenter {
            everywhere.addObserver(self, selector: #selector(heard), name: name, object: nil, suspensionBehavior: .deliverImmediately)
        } else {
            center.addObserver(self, selector: #selector(heard), name: name, object: nil)
        }
    }

    @objc private func heard() { act() }
}
