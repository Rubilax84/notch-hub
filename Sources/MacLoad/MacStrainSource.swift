import AppKit
import LoadCore

/// Watches a closed hub's Mac by the notices macOS sends by itself.
///
/// It tells of heat and of short memory, but not of a growing load. So the load is looked at when a notice comes,
/// also when an app comes to the front, and again by itself: every 10 seconds while what was seen suggests work, else
/// every 30, or jobs in the background could choke a calm Mac unseen. A look is three system calls.
public struct MacStrainSource: StrainSource {
    static let pause = Duration.seconds(10), calmPause = Duration.seconds(30)

    private let system: System
    private let pause: Duration
    private let calmPause: Duration

    /// What is asked of macOS.
    struct System: Sendable {
        var signs: @Sendable () -> StrainSigns
        /// Calls back with each notice for as long as what it returns is held.
        var notices: @Sendable (_ onNotice: @escaping @Sendable () -> Void) -> any Sendable
    }

    public init() { self.init(system: .ofThisMac) }

    init(system: System, pause: Duration = Self.pause, calmPause: Duration = Self.calmPause) {
        self.system = system
        self.pause = pause
        self.calmPause = calmPause
    }

    public func signs() -> AsyncStream<StrainSigns> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let work = Task.detached(priority: .utility) { [system, pause, calmPause] in
                // Notices that come together are one reason to look.
                let (reasons, reason) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
                let watch = system.notices { reason.yield() }
                reason.yield()
                var told: StrainSigns?, again: Task<Void, Never>?
                for await _ in reasons {
                    again?.cancel()
                    let signs = system.signs()
                    if signs != told { continuation.yield(signs) }
                    told = signs
                    let next = signs.suggestWork ? pause : calmPause
                    again = Task {
                        try? await Task.sleep(for: next, tolerance: next / 5)
                        if !Task.isCancelled { reason.yield() }
                    }
                }
                again?.cancel()
                withExtendedLifetime(watch) {}
            }
            continuation.onTermination = { _ in work.cancel() }
        }
    }
}

extension MacStrainSource.System {
    static let ofThisMac = Self(
        signs: {
            StrainSigns(heat: .init(ProcessInfo.processInfo.thermalState), isMemoryShort: isMemoryShort(level: Sysctl.number("kern.memorystatus_vm_pressure_level")), load: load())
        },
        notices: { SystemNotices(onNotice: $0) }
    )

    /// The levels are those of the notice: 1 is normal, 2 a warning, 4 critical.
    static func isMemoryShort(level: Int?) -> Bool { (level ?? 1) >= 2 }

    private static func load() -> Double {
        var load = 0.0
        return getloadavg(&load, 1) == 1 ? load / Double(ProcessInfo.processInfo.activeProcessorCount) : 0
    }
}

extension StrainSigns.Heat {
    init(_ state: ProcessInfo.ThermalState) {
        self = switch state {
        case .nominal: .nominal
        case .fair: .fair
        case .serious, .critical: .serious
        @unknown default: .serious
        }
    }
}

/// The notices macOS sends when something about heat, memory or the apps in use has changed.
private final class SystemNotices: @unchecked Sendable { // nothing in it changes after it is made
    private let memory: any DispatchSourceMemoryPressure
    private let observers: [(center: NotificationCenter, observer: any NSObjectProtocol)]

    init(onNotice: @escaping @Sendable () -> Void) {
        memory = DispatchSource.makeMemoryPressureSource(eventMask: .all, queue: .global(qos: .utility))
        memory.setEventHandler(handler: onNotice)
        memory.activate()
        let workspace = NSWorkspace.shared.notificationCenter
        observers = [
            (NotificationCenter.default, ProcessInfo.thermalStateDidChangeNotification),
            (workspace, NSWorkspace.didActivateApplicationNotification), (workspace, NSWorkspace.didLaunchApplicationNotification),
            (workspace, NSWorkspace.didWakeNotification),
        ].map { center, name in (center, center.addObserver(forName: name, object: nil, queue: nil) { _ in onNotice() }) }
    }

    deinit {
        memory.cancel()
        observers.forEach { $0.center.removeObserver($0.observer) }
    }
}
