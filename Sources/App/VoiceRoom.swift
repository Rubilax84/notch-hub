import Announcing
import MacQuiet

/// Whether it is a time to be quiet: by the hub itself, and then by the Mac, which is asked only where the hub has nothing against it.
@MainActor
final class VoiceRoom: QuietSource {
    /// The user has the hub open.
    var isLookedAt: () -> Bool = { false }
    private let choices: VoiceChoices
    private let mac: any MacWatching

    init(_ choices: VoiceChoices, _ mac: any MacWatching) { (self.choices, self.mac) = (choices, mac) }

    func start(onBegin: @escaping @MainActor @Sendable () -> Void) { mac.start(onBegin: onBegin) }
    func stop() { mac.stop() }

    func quiet() async -> Quiet {
        if choices.isMuted { return Quiet([.muted]) }
        return isLookedAt() ? Quiet([.looking]) : await mac.quiet()
    }

    func isInCall() async -> Bool { await mac.isInCall() }
}

/// What this Mac has to say about it.
@MainActor
protocol MacWatching: QuietSource {
    func start(onBegin: @escaping @MainActor @Sendable () -> Void)
    func stop()
}

extension MacQuiet: MacWatching {}
