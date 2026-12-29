import Foundation
import IOKit.ps
import KeepAwake
import notify

/// What this Mac runs on, by the notices macOS sends when that changes.
public struct MacPowerSource: PowerSource {
    private let system: System

    /// What is asked of macOS.
    struct System: Sendable {
        var state: @Sendable () -> PowerState
        /// Calls back with each notice for as long as what it returns is held.
        var notices: @Sendable (_ onNotice: @escaping @Sendable () -> Void) -> any Sendable
    }

    public init() { self.init(system: .ofThisMac) }

    init(system: System) { self.system = system }

    public func states() -> AsyncStream<PowerState> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let work = Task.detached(priority: .utility) { [system] in
                // Notices that come together are one reason to look.
                let (reasons, reason) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
                let watch = system.notices { reason.yield() }
                reason.yield()
                var told: PowerState?
                for await _ in reasons {
                    let state = system.state()
                    if state != told { continuation.yield(state) }
                    told = state
                }
                withExtendedLifetime(watch) {}
            }
            continuation.onTermination = { _ in work.cancel() }
        }
    }
}

extension MacPowerSource.System {
    static let ofThisMac = Self(
        state: {
            guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return PowerState(provider: nil, sources: []) }
            let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] ?? []
            return PowerState(
                provider: IOPSGetProvidingPowerSourceType(snapshot)?.takeUnretainedValue() as String?,
                sources: sources.compactMap { IOPSGetPowerSourceDescription(snapshot, $0)?.takeUnretainedValue() as? [String: Any] }
            )
        },
        notices: { PowerNotices(onNotice: $0) }
    )
}

extension PowerState {
    /// `provider` and `sources` as macOS describes them. Where it says nothing, the Mac has no battery that could run down.
    init(provider: String?, sources: [[String: Any]]) {
        let charges = sources.compactMap { source -> Int? in
            guard let type = source[kIOPSTypeKey] as? String, [kIOPSInternalBatteryType, kIOPSUPSType].contains(type),
                  let charge = source[kIOPSCurrentCapacityKey] as? Int, let most = source[kIOPSMaxCapacityKey] as? Int, most > 0 else { return nil }
            return charge * 100 / most
        }
        self.init(isOnMains: provider == nil || provider == kIOPMACPowerKey, charge: charges.min())
    }
}

/// The notices of the power system. They come through `notify(3)`, which needs no run loop.
private final class PowerNotices: Sendable {
    private let tokens: [Int32]

    init(onNotice: @escaping @Sendable () -> Void) {
        tokens = [kIOPSNotifyPowerSource, kIOPSNotifyAnyPowerSource].compactMap { name in
            var token = NOTIFY_TOKEN_INVALID
            return notify_register_dispatch(name, &token, .global(qos: .utility)) { _ in onNotice() } == NOTIFY_STATUS_OK ? token : nil
        }
    }

    deinit { tokens.forEach { notify_cancel($0) } }
}
