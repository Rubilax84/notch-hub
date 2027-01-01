import Foundation
import Observation
import PhoneRelay

/// Connects this Mac with a chat and lets go of it again. What it learns of the relay only by asking is asked only while the user looks.
@MainActor @Observable
final class PhoneConnection {
    enum State: Equatable {
        /// Nobody has looked yet.
        case unknown
        case none
        /// The relay is asked for a link.
        case asking
        /// Somebody has to open it.
        case offered(URL)
        /// Nobody waits for the link any more, and the relay is asked whether somebody has taken it after all.
        case checking
        case connected(name: String?)
    }

    enum Trouble: CaseIterable {
        case unreachable, busy, refused
        /// Nobody has taken the link in time.
        case tooOld
        case notKept
        /// It was connected at the last start, and there is nothing left to tell with whom.
        case forgotten
        /// Ended in the chat.
        case stopped, blocked
    }

    enum Change { case begun, ended, found }

    /// When to ask again, and for how long. By a clock that goes on while the Mac sleeps, as that of the relay does.
    struct Pace {
        var now: () -> ContinuousClock.Instant = { .now }
        var sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    }

    static let pause = Duration.seconds(3)
    /// As long as the relay takes the code.
    static let codeLives = Duration.seconds(15 * 60)

    private(set) var state = State.unknown
    private(set) var trouble: Trouble?
    /// Of the chat it is connected with.
    @ObservationIgnored private(set) var secret: PhoneSecret?
    @ObservationIgnored var onChange: (Change) -> Void = { _ in }

    @ObservationIgnored private let line: any PhoneLine
    @ObservationIgnored private let keeper: any LinkKeeping
    @ObservationIgnored private let pace: Pace
    /// Kept nowhere else until somebody has taken it.
    @ObservationIgnored private var offer: PhoneOffer?
    @ObservationIgnored private var attempt: Task<Void, Never>?

    init(_ line: any PhoneLine, _ keeper: any LinkKeeping, pace: Pace = Pace()) { (self.line, self.keeper, self.pace) = (line, keeper, pace) }

    /// With whom it was connected at the last start. `isExpected`: with somebody, or the user is to know that it is not so any more.
    func load(isExpected: Bool) async {
        guard state == .unknown else { return }
        let link = await keeper.link()
        guard state == .unknown else { return }
        if let link {
            (secret, state) = (link.secret, .connected(name: link.name))
            onChange(.found)
        } else {
            (state, trouble) = (.none, isExpected ? .forgotten : nil)
            onChange(.ended)
        }
    }

    func connect() {
        guard state == .none else { return }
        (state, trouble) = (.asking, nil)
        attempt = Task { await tryToConnect() }
    }

    /// The user does not want it. Whoever takes the link now is told that it is too old.
    func cancel() {
        guard let offer = breakOff() else { return }
        Task { try? await line.remove(offer.secret) }
    }

    /// The user looks no longer, and may just have taken the link.
    func leave() { giveUp(nil) }

    func disconnect() {
        guard let secret else { return }
        end(nil)
        Task {
            await keeper.drop()
            try? await line.remove(secret)
        }
    }

    /// The relay knows this link no more.
    func lose(_ why: Trouble) {
        end(why)
        Task { await keeper.drop() }
    }

    private func end(_ why: Trouble?) {
        (secret, state, trouble) = (nil, .none, why)
        onChange(.ended)
    }

    // MARK: Connecting

    private func tryToConnect() async {
        do throws(PhoneFailure) {
            let offer = try await line.offer()
            // Nobody has seen the link, and so nobody can have taken it. What is asked in a task that is cancelled goes nowhere.
            if Task.isCancelled { return _ = Task { try? await line.remove(offer.secret) } }
            (self.offer, state) = (offer, .offered(offer.address))
            let end = pace.now() + Self.codeLives
            while pace.now() < end {
                try? await pace.sleep(Self.pause)
                if Task.isCancelled { return }
                if await isDone(offer) || Task.isCancelled { return }
            }
            giveUp(.tooOld)
        } catch {
            if !Task.isCancelled { fail(Trouble(error)) }
        }
    }

    /// Asks once. A failure on the way is told of and ends nothing: the next time it may be right.
    private func isDone(_ offer: PhoneOffer) async -> Bool {
        do throws(PhoneFailure) {
            let found = try await line.state(of: offer.secret)
            if Task.isCancelled { return true }
            trouble = nil
            guard case .connected(let name) = found else { return false }
            await settle(offer, name)
            return true
        } catch {
            if Task.isCancelled { return true }
            guard error == .notLinked else {
                trouble = Trouble(error)
                return false
            }
            fail(.tooOld)
            return true
        }
    }

    /// Ends the attempt and gives back its link, if there was one.
    private func breakOff() -> PhoneOffer? {
        guard let attempt else { return nil }
        attempt.cancel()
        defer { (self.attempt, offer, state, trouble) = (nil, nil, .none, nil) }
        return offer
    }

    /// A link that nobody waits for any more is not left behind, unless somebody has taken it: then the chat says so, and the hub has to know.
    private func giveUp(_ why: Trouble?) {
        guard let offer = breakOff() else { return }
        state = .checking
        Task {
            if case .connected(let name)? = try? await line.state(of: offer.secret) { return await settle(offer, name) }
            fail(why)
            try? await line.remove(offer.secret)
        }
    }

    private func settle(_ offer: PhoneOffer, _ name: String?) async {
        (attempt, self.offer) = (nil, nil) // from here on it cannot be broken off
        do throws(LinkNotKept) {
            try await keeper.keep(KeptLink(secret: offer.secret, name: name))
            (secret, state) = (offer.secret, .connected(name: name))
            onChange(.begun)
        } catch {
            fail(.notKept)
            try? await line.remove(offer.secret)
        }
    }

    private func fail(_ why: Trouble?) { (attempt, offer, state, trouble) = (nil, nil, .none, why) }
}

private extension PhoneConnection.Trouble {
    init(_ failure: PhoneFailure) {
        self = switch failure {
        case .unreachable: .unreachable
        case .busy: .busy
        case .notLinked, .blocked, .soon, .day, .refused: .refused
        }
    }
}
