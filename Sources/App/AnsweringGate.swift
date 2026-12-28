/// Whether requests are taken in now. They are only while somebody can see and answer them here; otherwise Claude asks by itself at once.
@MainActor
final class AnsweringGate {
    enum Need: CaseIterable {
        /// The user wants to answer from the notch.
        case wanted
        /// The module that draws the cards runs.
        case drawn
        /// There is a display with room for the hub.
        case shown
        case awake
        /// The user's own session is the one on the screen.
        case present
    }

    /// The last two hold until macOS says otherwise. The others are told by whoever knows.
    private var unmet: Set<Need> = [.wanted, .drawn, .shown]
    private let orders: AsyncStream<Bool>.Continuation

    /// `apply` is called with each change, one after the other and leaving none out: shut and at once open again still has to let go of
    /// what was open, and an old "open" must not come after a later "shut". It begins shut.
    init(_ apply: @escaping @Sendable (_ isOpen: Bool) async -> Void) {
        let (stream, orders) = AsyncStream.makeStream(of: Bool.self, bufferingPolicy: .unbounded)
        self.orders = orders
        // Not on the main thread: a busy screen must not hold up the letting go.
        Task.detached { for await isOpen in stream { await apply(isOpen) } }
    }

    deinit { orders.finish() }

    func has(_ need: Need) -> Bool { !unmet.contains(need) }

    func set(_ need: Need, _ isMet: Bool) {
        let wasOpen = unmet.isEmpty
        if isMet { unmet.remove(need) } else { unmet.insert(need) }
        if unmet.isEmpty != wasOpen { orders.yield(unmet.isEmpty) }
    }
}
