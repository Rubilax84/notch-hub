import AppKit
import CodeHosts
import Network

/// What the Mac itself tells: whether its display is on and whether it has a network. Without a network there is no use in asking, and with the display
/// off only if somebody hears of it elsewhere.
public struct MacNews: CodeNews {
    enum Fact: Equatable, Sendable { case display(isOn: Bool), network(isThere: Bool) }

    private let facts: @Sendable () -> AsyncStream<Fact>
    private let isHeardElsewhere: @MainActor @Sendable () -> Bool

    /// `isHeardElsewhere` is asked each time the display goes off: whether what is new reaches the user without it.
    public init(isHeardElsewhere: @escaping @MainActor @Sendable () -> Bool) { self.init(facts: Self.ofThisMac, isHeardElsewhere: isHeardElsewhere) }

    init(facts: @escaping @Sendable () -> AsyncStream<Fact>, isHeardElsewhere: @escaping @MainActor @Sendable () -> Bool = { false }) {
        (self.facts, self.isHeardElsewhere) = (facts, isHeardElsewhere)
    }

    public func signals() -> AsyncStream<CodeSignal> {
        AsyncStream { continuation in
            let following = Task {
                var state = Presence()
                for await fact in facts() {
                    if fact == .display(isOn: false), await isHeardElsewhere() { continue }
                    if let signal = state.hear(fact) { continuation.yield(signal) }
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
            network.start(queue: DispatchQueue(label: "NotchHub.MacNews", qos: .utility))
            let display = [(NSWorkspace.screensDidSleepNotification, false), (NSWorkspace.screensDidWakeNotification, true)].map { name, isOn in
                Task { @MainActor in
                    for await _ in NSWorkspace.shared.notificationCenter.notifications(named: name).map({ _ in () }) { continuation.yield(.display(isOn: isOn)) }
                }
            }
            continuation.onTermination = { _ in
                network.cancel()
                display.forEach { $0.cancel() }
            }
        }
    }
}

/// Makes one signal of both facts, and only when it is another one.
struct Presence {
    private var isDisplayOn = true
    private var isNetworkThere = true

    mutating func hear(_ fact: MacNews.Fact) -> CodeSignal? {
        let before = isDisplayOn && isNetworkThere
        switch fact {
        case .display(let isOn): isDisplayOn = isOn
        case .network(let isThere): isNetworkThere = isThere
        }
        let after = isDisplayOn && isNetworkThere
        return before == after ? nil : after ? .askNow : .hold
    }
}
