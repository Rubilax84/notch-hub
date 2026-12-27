@testable import AgentsFeature
import AppKit
import Core
@testable import NotchShell
import SwiftUI
import Testing
import TestSupport

private func session(_ id: String, _ activity: Session.Activity, since: Double = 0, name: String? = nil) -> Session {
    Session(id: SessionID(source: .test, value: id), name: name ?? id, folder: URL(filePath: "/work/\(id)"), activity: activity, since: Date(timeIntervalSince1970: since), processID: 1)
}

@MainActor private let noRequests = RequestStore(broker: RequestBroker()) {}

@MainActor
private func signal(_ store: AgentsStore) -> HubSignal { HubSignal(sessions: store, requests: noRequests) }

@MainActor
struct AgentsStoreTests {
    private final class Log { var signals: [HubSignal] = []; var record: () -> Void = {} }

    @Test func putsTheMostUrgentFirstThenTheLatest() async {
        let store = AgentsStore {}
        await store.follow(ListSource(lists: [
            [session("done", .working)],
            [session("odd", .unknown), session("old", .idle, since: 1), session("recent", .idle, since: 2), session("done", .idle),
             session("b", .working, since: 5), session("a", .working, since: 5), session("ask", .waiting)],
        ]))
        #expect(store.rows.map(\.session.id.value) == ["ask", "a", "b", "done", "recent", "old", "odd"])
        #expect(store.rows.map(\.status) == [.waiting, .working, .working, .finished, .idle, .idle, .unknown])
    }

    @Test func tellsTheShellOfEveryChange() async {
        let log = Log()
        let store = AgentsStore { log.record() }
        log.record = { log.signals.append(signal(store)) }
        await store.follow(ListSource(lists: [
            [session("a", .working), session("b", .working)],
            [session("a", .waiting), session("b", .working)],
            [session("a", .idle), session("b", .idle)],
        ]))
        store.markSeen()
        #expect(log.signals.map(\.state) == [.working, .waiting, .finished, .quiet])
        #expect(log.signals.map(\.count) == [2, 1, 1, 0])
        #expect(log.signals.map(\.label) == ["2 sessions working", "1 session waiting for you", "1 session finished", "Notch Hub, nothing is running"])
    }

    @Test(arguments: [[SessionRow.Status.idle], [.unknown], []])
    func isQuietWithNothingToTell(statuses: [SessionRow.Status]) {
        #expect(HubSignal(statuses).state == .quiet)
    }

    @Test(arguments: [
        (Session.Activity.working, 59.0, "Just now"), (.working, -5, "Just now"), (.working, 119, "1 min"), (.waiting, 7300, "2 hr"),
        (.idle, 59, "Just now"), (.idle, 7300, "2 hr. ago"), (.unknown, 180, "3 min. ago"),
    ])
    func tellsTheTime(activity: Session.Activity, elapsed: Double, expected: String) {
        let row = SessionRow(session: session("a", activity, since: Date.now.timeIntervalSince1970 - elapsed), isFinished: false)
        #expect(row.time(at: .now, locale: Locale(identifier: "en_US")) == expected)
    }

    @Test func putsTheSessionsOfAllSourcesTogether() async {
        let store = AgentsStore {}, other = AgentSource(name: "Another")
        let stranger = Session(id: SessionID(source: other, value: "a"), name: "stranger", folder: URL(filePath: "/x"), activity: .working, since: .distantPast, processID: 2)
        await store.follow(ListSource(lists: [[session("a", .working)]]))
        await store.follow(ListSource(lists: [[stranger]], source: other))
        #expect(Set(store.rows.map(\.id)).count == 2)
        #expect(store.session(stranger.id)?.name == "stranger" && store.session(nil) == nil)

        await store.follow(ListSource([.failing(.unreadable)])) // one that fails leaves the other alone
        #expect(store.rows.map(\.session.name) == ["stranger"])
        #expect(store.failures.map(\.source) == [.test] && store.failures.map(\.reason) == [.unreadable])
        await store.follow(ListSource([.failing(.noAccess, showing: [session("a", .idle)])], source: .test))
        #expect(store.rows.count == 2 && store.failures.map(\.reason) == [.noAccess])
        await store.follow(ListSource([.nothing]))
        #expect(store.rows.count == 1 && store.failures.isEmpty)
    }

    @Test func oneSessionOpenTwiceIsTwoRows() async {
        let store = AgentsStore {}
        let twice = [Int32(1), 2].map { Session(id: SessionID(source: .test, value: "a"), name: "a", folder: URL(filePath: "/x"), activity: .idle, since: .distantPast, processID: $0) }
        await store.follow(ListSource(lists: [twice]))
        #expect(Set(store.rows.map(\.id)).count == 2)
    }

    @Test func saysQuietlyWhatDoesNotWork() {
        #expect(ListNotes(failures: [], isAnsweringOff: false).notes.isEmpty)
        #expect(ListNotes(failures: [(.test, .noAccess), (.test, .unreadable)], isAnsweringOff: true).notes
            == ["No access to some of Claude’s sessions", "Claude’s sessions cannot be read", "Answering is off"])
    }

    @Test func everyStatusHasASymbolThatExists() {
        for status in SessionRow.Status.allCases {
            #expect(NSImage(systemSymbolName: status.symbol, accessibilityDescription: nil) != nil, "\(status)")
        }
    }
}
