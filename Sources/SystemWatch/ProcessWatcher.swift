import Dispatch

/// Calls back when one of the watched processes ends, or for another `event`. Used on `queue` only.
public final class ProcessWatcher {
    private let queue: DispatchQueue
    private let event: DispatchSource.ProcessEvent
    private let onEvent: () -> Void
    private var sources: [Int32: any DispatchSourceProcess] = [:]

    public init(queue: DispatchQueue, for event: DispatchSource.ProcessEvent = .exit, onEvent: @escaping () -> Void) {
        self.queue = queue
        self.event = event
        self.onEvent = onEvent
    }

    deinit { sources.values.forEach { $0.cancel() } }

    /// These processes and no others.
    public func watch(_ processes: Set<Int32>) {
        for gone in Set(sources.keys).subtracting(processes) {
            sources.removeValue(forKey: gone)?.cancel()
        }
        for process in processes where sources[process] == nil {
            let source = DispatchSource.makeProcessSource(identifier: process, eventMask: event, queue: queue)
            source.setEventHandler { [weak self] in self?.onEvent() }
            source.activate()
            sources[process] = source
        }
    }
}
