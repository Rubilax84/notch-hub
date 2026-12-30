@testable import MacNews
import Testing

struct NetworkNewsTests {
    @Test(arguments: [
        (NetworkNews.Fact.network(isThere: true), [NetworkNews.Fact.network(isThere: true)]), // another network, or a VPN
        (.network(isThere: false), [.network(isThere: true)]),
        (.network(isThere: true), [.network(isThere: false), .network(isThere: true)]),
        (.network(isThere: false), [.woke]),
    ])
    func tellsOfAnotherNetworkAndOfWaking(first: NetworkNews.Fact, then: [NetworkNews.Fact]) async {
        #expect(await isChance(first, then))
    }

    @Test(arguments: [
        (NetworkNews.Fact.network(isThere: true), [NetworkNews.Fact]()), // only how it stands
        (.network(isThere: true), [.network(isThere: false)]),
        (.network(isThere: false), [.network(isThere: false)]),
    ])
    func saysNothingWhereNothingIsBetter(first: NetworkNews.Fact, then: [NetworkNews.Fact]) async {
        #expect(await !isChance(first, then))
    }

    private func isChance(_ first: NetworkNews.Fact, _ then: [NetworkNews.Fact]) async -> Bool {
        let (stream, tell) = AsyncStream.makeStream(of: NetworkNews.Fact.self)
        ([first] + then).forEach { tell.yield($0) }
        tell.finish()
        for await _ in NetworkNews(facts: { stream }).chances() { return true }
        return false
    }
}
