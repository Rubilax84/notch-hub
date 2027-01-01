import Announcing
import AppKit

/// Whether this Mac asks for quiet: what it says of the screen, of sleep, of VoiceOver, of the microphone and of the output.
///
/// Everything is asked anew each time, and nothing between. Only sleep is told by notices, and they end at once what is being said.
@MainActor
public final class MacQuiet {
    /// What the Mac is asked. Whatever it does not answer is no reason.
    struct Questions: Sendable {
        /// Takes some hundredths of a second, so never on the main thread.
        var sound: @Sendable () -> Set<Quiet.Reason> = { MacSound().reasons }
        var session: @MainActor @Sendable () -> [String: Any]? = { CGSessionCopyCurrentDictionary() as? [String: Any] }
        var hasVoiceOver: @MainActor @Sendable () -> Bool = { NSWorkspace.shared.isVoiceOverEnabled }
        var now: @MainActor @Sendable () -> ContinuousClock.Instant = { .now }
    }

    /// After waking the user finds their way first, and what is told then is often of before.
    static let waking = Duration.seconds(10)

    private enum Sleep { case awake, asleep, woken(ContinuousClock.Instant) }

    private let questions: Questions
    private let centers: (workspace: NotificationCenter, everywhere: NotificationCenter)
    private var sleep = Sleep.awake
    private var observers: [(center: NotificationCenter, token: any NSObjectProtocol)] = []

    public convenience init() { self.init(Questions(), workspace: NSWorkspace.shared.notificationCenter, everywhere: DistributedNotificationCenter.default()) }

    init(_ questions: Questions, workspace: NotificationCenter, everywhere: NotificationCenter) {
        self.questions = questions
        centers = (workspace, everywhere)
    }

    /// `onBegin` is called when the screen is locked, the Mac is going to sleep or somebody else's session comes to the front. Until `stop`.
    public func start(onBegin: @escaping @MainActor @Sendable () -> Void) {
        stop()
        observe(centers.workspace, NSWorkspace.willSleepNotification) { $0.sleep = .asleep; onBegin() }
        observe(centers.workspace, NSWorkspace.didWakeNotification) { $0.sleep = .woken($0.questions.now()) }
        observe(centers.workspace, NSWorkspace.sessionDidResignActiveNotification) { _ in onBegin() }
        // Not in the public documentation. Without it a sentence is said to its end, and the next one is not begun.
        observe(centers.everywhere, Notification.Name("com.apple.screenIsLocked")) { _ in onBegin() }
    }

    public func stop() {
        observers.forEach { $0.center.removeObserver($0.token) }
        observers = []
        sleep = .awake
    }

    public func quiet() async -> Quiet {
        var reasons = atOnce()
        reasons.formUnion(await sound())
        return Quiet(reasons)
    }

    public func isInCall() async -> Bool { await sound().contains(.call) }

    @concurrent private func sound() async -> Set<Quiet.Reason> { questions.sound() }

    private func atOnce() -> Set<Quiet.Reason> {
        var reasons: Set<Quiet.Reason> = []
        // None for a session that is on no screen at all.
        let session = questions.session()
        if session?["CGSSessionScreenIsLocked"] as? Bool == true { reasons.insert(.locked) } // not in the public documentation either
        if session?[kCGSessionOnConsoleKey as String] as? Bool == false { reasons.insert(.away) }
        switch sleep {
        case .awake: break
        case .asleep: reasons.insert(.asleep)
        case .woken(let moment): if questions.now() - moment < Self.waking { reasons.insert(.asleep) }
        }
        if questions.hasVoiceOver() { reasons.insert(.voiceOver) }
        return reasons
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ act: @escaping @MainActor @Sendable (MacQuiet) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self.map(act) } }
        observers.append((center, token))
    }
}
