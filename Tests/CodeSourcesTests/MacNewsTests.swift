import CodeHosts
@testable import MacNews
import Synchronization
import Testing
import TestSupport

@Suite(.timeLimit(.minutes(1)))
struct MacNewsTests {
    @Test func asksAgainOnlyWhenBothTheDisplayAndTheNetworkAreThere() {
        var presence = Presence()
        #expect(presence.hear(.network(isThere: true)) == nil, "as was thought")
        #expect(presence.hear(.display(isOn: false)) == .hold)
        #expect(presence.hear(.network(isThere: false)) == nil)
        #expect(presence.hear(.display(isOn: true)) == nil, "still nobody to be reached")
        #expect(presence.hear(.network(isThere: true)) == .askNow)
        #expect(presence.hear(.network(isThere: false)) == .hold && presence.hear(.network(isThere: false)) == nil)
    }

    @Test func passesOnWhatTheMacTellsUntilItEnds() async {
        let news = MacNews(facts: { AsyncStream { continuation in
            for fact in [MacNews.Fact.network(isThere: true), .display(isOn: false), .display(isOn: true)] { continuation.yield(fact) }
            continuation.finish()
        } })
        var heard: [CodeSignal] = []
        for await signal in news.signals() { heard.append(signal) }
        #expect(heard == [.hold, .askNow])
    }

    @Test func letsGoOfTheMacWhenNobodyListens() async {
        let (facts, teller) = AsyncStream.makeStream(of: MacNews.Fact.self)
        let isLetGo = Flag()
        teller.onTermination = { _ in isLetGo.raise() }
        let listening = Task { for await _ in MacNews(facts: { facts }).signals() {} }
        try? await Task.sleep(for: .milliseconds(20))
        listening.cancel()
        #expect(await eventually { isLetGo.isRaised })
    }

    @Test func theRealOneEndsWhenItIsCancelled() async {
        let listening = Task { for await _ in MacNews().signals() {} }
        try? await Task.sleep(for: .milliseconds(30))
        listening.cancel()
        await listening.value
    }
}

private final class Flag: Sendable {
    private let state = Mutex(false)
    var isRaised: Bool { state.withLock { $0 } }
    func raise() { state.withLock { $0 = true } }
}
