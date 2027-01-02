import Foundation
import NotchShell
@testable import NotchHub
@testable import PhoneRelay
import PhoneWords
import TestSupport

extension PhoneSecret { static func made(_ sign: Character) -> PhoneSecret { PhoneSecret(String(repeating: sign, count: 43))! } }

/// A relay as a test says. An answer that is `held` comes when it is let go.
@MainActor
final class FakeLine: PhoneLine {
    enum Ask: Equatable { case offer, state(PhoneSecret), remove(PhoneSecret), send(PhoneFact, Int, PhoneSecret) }

    private(set) var asked: [Ask] = []
    private(set) var messages: [PhoneMessage] = []
    var failsToOffer: PhoneFailure?, failsToSend: PhoneFailure?
    var state: Result<PhoneState, PhoneFailure> = .success(.waiting)
    var isHeld = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var signs = Array("abcdef")

    static let link = URL(string: "https://t.me/invented_bot?start=abcdefghijklmnopqrstuv")!
    var sent: [PhoneFact] { asked.compactMap { if case .send(let fact, _, _) = $0 { fact } else { nil } } }
    var states: Int { asked.count { if case .state = $0 { true } else { false } } }
    var removed: [PhoneSecret] { asked.compactMap { if case .remove(let secret) = $0 { secret } else { nil } } }
    var isAwaited: Bool { !waiting.isEmpty }

    func letGo() {
        isHeld = false
        waiting.forEach { $0.resume() }
        waiting = []
    }

    private func ask(_ ask: Ask) async {
        asked.append(ask)
        if isHeld { await withCheckedContinuation { waiting.append($0) } }
    }

    func offer() async throws(PhoneFailure) -> PhoneOffer {
        await ask(.offer)
        if let failsToOffer { throw failsToOffer }
        return PhoneOffer(secret: .made(signs.removeFirst()), address: Self.link)
    }

    func state(of secret: PhoneSecret) async throws(PhoneFailure) -> PhoneState {
        await ask(.state(secret))
        return try state.get()
    }

    func remove(_ secret: PhoneSecret) async throws(PhoneFailure) { await ask(.remove(secret)) }

    func send(_ message: PhoneMessage, by secret: PhoneSecret) async throws(PhoneFailure) {
        messages.append(message)
        await ask(.send(message.fact, message.more, secret))
        if let failsToSend { throw failsToSend }
    }
}

@MainActor
final class FakeKeeping: LinkKeeping {
    private(set) var kept: KeptLink?, reads = 0
    var fails = false

    init(_ kept: KeptLink? = nil) { self.kept = kept }

    func link() async -> KeptLink? {
        reads += 1
        await Task.yield()
        return kept
    }

    func keep(_ link: KeptLink) async throws(LinkNotKept) {
        await Task.yield()
        if fails { throw LinkNotKept() }
        kept = link
    }

    func drop() async { kept = nil }
}

@MainActor
final class FakeHub: HubToJoin {
    private(set) var audience: [any HubAudience] = []
    func join(_ listener: any HubAudience) { audience.append(listener) }
    func leave(_ listener: any HubAudience) { audience.removeAll { $0 === listener } }
}

extension PhoneConnection.Pace {
    @MainActor init(_ clock: TestClock) { self.init(now: { clock.now }, sleep: { try await clock.sleep(until: clock.now + $0, tolerance: nil) }) }
}
