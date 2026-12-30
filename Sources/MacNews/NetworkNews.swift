import AppKit
import Network

/// Tells when a try to reach something far away may go better than the last: this Mac has woken, or its network is another one than before.
public struct NetworkNews: Sendable {
    enum Fact: Equatable, Sendable { case woke, network(isThere: Bool) }

    private let facts: @Sendable () -> AsyncStream<Fact>

    public init() { self.init(facts: Self.ofThisMac) }

    init(facts: @escaping @Sendable () -> AsyncStream<Fact>) { self.facts = facts }

    public func chances() -> AsyncStream<Void> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let following = Task {
                var isKnown = false
                for await fact in facts() {
                    switch fact {
                    case .woke: continuation.yield()
                    case .network(let isThere):
                        // The first only says how it stands. Later ones come also when it stays there and leads elsewhere, as with a VPN.
                        if isKnown, isThere { continuation.yield() }
                        isKnown = true
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in following.cancel() }
        }
    }

    /// The system tells of both by itself; nothing is looked at again and again.
    @Sendable private static func ofThisMac() -> AsyncStream<Fact> {
        AsyncStream { continuation in
            let network = NWPathMonitor()
            network.pathUpdateHandler = { continuation.yield(.network(isThere: $0.status == .satisfied)) }
            network.start(queue: DispatchQueue(label: "NotchHub.NetworkNews", qos: .utility))
            let waking = Task { @MainActor in
                for await _ in NSWorkspace.shared.notificationCenter.notifications(named: NSWorkspace.didWakeNotification).map({ _ in () }) { continuation.yield(.woke) }
            }
            continuation.onTermination = { _ in
                network.cancel()
                waking.cancel()
            }
        }
    }
}
