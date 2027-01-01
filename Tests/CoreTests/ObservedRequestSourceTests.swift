import Core
import Foundation
import Synchronization
import Testing

struct ObservedRequestSourceTests {
    private struct Given: RequestSource {
        let ids: [RequestID]
        func events() -> AsyncStream<RequestEvent> {
            AsyncStream { stream in
                ids.forEach { stream.yield(.closed($0)) }
                stream.finish()
            }
        }
    }

    private static func id(_ event: RequestEvent) -> RequestID { switch event { case .closed(let id): id; case .arrived(let request): request.id } }

    @Test func eachIsShownAndPassedOnInItsOrder() async {
        let ids = (0..<3).map { _ in RequestID(UUID()) }, shown = Mutex<[RequestID]>([])
        var passed: [RequestID] = []
        for await event in ObservedRequestSource(Given(ids: ids), observer: { event in shown.withLock { $0.append(Self.id(event)) } }).events() {
            #expect(shown.withLock { $0.contains(Self.id(event)) }, "shown before it is passed on")
            passed.append(Self.id(event))
        }
        #expect(passed == ids && shown.withLock { $0 } == ids)
    }
}
