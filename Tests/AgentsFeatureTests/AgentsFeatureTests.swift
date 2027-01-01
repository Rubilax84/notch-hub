@testable import AgentsFeature
import AppKit
import Core
import HubStyle
@testable import HubKit
@testable import NotchShell
import PhoneWords
import SwiftUI
import Testing
import TestSupport

private func session(_ id: String, _ activity: Session.Activity, since: Double = 0, name: String? = nil) -> Session {
    Session(id: SessionID(source: .test, value: id), name: name ?? id, folder: URL(filePath: "/work/\(id)"), activity: activity, since: Date(timeIntervalSince1970: since), processID: 1)
}

@MainActor
struct AgentsStoreTests {
    private final class Log { var glances: [Glance?] = []; var record: () -> Void = {} }

    @Test func putsTheMostUrgentFirstThenTheLatest() async {
        let store = AgentsStore {}
        store.showsIdle = true
        await store.follow(ListSource(lists: [
            [session("done", .working)],
            [session("odd", .unknown), session("old", .idle, since: 1), session("recent", .idle, since: 2), session("done", .idle),
             session("b", .working, since: 5), session("a", .working, since: 5), session("ask", .waiting)],
        ]))
        #expect(store.rows.map(\.session.id.value) == ["ask", "a", "b", "done", "recent", "old", "odd"])
        #expect(store.rows.map(\.status) == [.waiting, .working, .working, .finished, .idle, .idle, .unknown])
    }

    @Test func oneInWhichNothingHappensIsShownOnlyWhenAskedFor() async {
        var changes = 0
        let store = AgentsStore { changes += 1 }
        await store.follow(ListSource(lists: [
            [session("ends", .working), session("rests", .idle)], [session("ends", .idle), session("rests", .idle), session("odd", .unknown), session("asks", .waiting)],
        ]))
        store.markSeen()
        #expect(store.rows.map(\.session.name) == ["asks", "ends", "odd"], "one that has ended stays until its result is put away")
        #expect(store.resting.map(\.session.name) == ["rests"])
        store.clear(store.rows)
        #expect(store.rows.map(\.session.name) == ["asks", "odd"] && Set(store.resting.map(\.session.name)) == ["ends", "rests"])
        changes = 0
        store.showsIdle = true
        #expect(Set(store.rows.map(\.session.name)) == ["asks", "odd", "ends", "rests"] && store.resting.isEmpty && changes == 1)
        store.showsIdle = true
        #expect(changes == 1)
    }

    /// One of a program's own is told only when those are asked for.
    @Test func ofBackgroundSessionsNoneIsCounted() async {
        let store = AgentsStore {}
        let job = Session(id: SessionID(source: .test, value: "job"), name: "job", folder: URL(filePath: "/"), activity: .idle, since: .distantPast, processID: 1, isBackground: true)
        await store.follow(ListSource(lists: [[job, session("mine", .idle)]]))
        #expect(store.resting.map(\.session.name) == ["mine"])
        store.showsBackground = true
        #expect(store.resting.count == 2)
    }

    @Test func aSessionWithoutAWindowIsNoButton() async {
        var asked: [String] = [], changes = 0
        let store = AgentsStore(hasWindow: { asked.append($0.name); return $0.name != "tmux" }) { changes += 1 }
        await store.follow(ListSource(lists: [[session("tmux", .working), session("term", .working)], [session("tmux", .waiting), session("term", .working)]]))
        #expect(store.rows.map(\.opens) == [false, true] && asked.sorted() == ["term", "tmux"], "each is looked for once")
        #expect(store.notes(isAnsweringOff: false).isEmpty, "that it cannot be opened is no trouble")
        changes = 0
        let term = store.rows[1].session
        store.miss(term) // its app has gone since
        #expect(store.rows.map(\.opens) == [false, false] && store.missed == term && changes == 1)
        #expect(store.notes(isAnsweringOff: true).map(\.words) == ["term has no window to open", "Answering could not start"])
        #expect(store.notes(isAnsweringOff: true).map(\.isTrouble) == [false, true] && Set(store.notes(isAnsweringOff: true).map(\.symbol)).count == 2, "a click that found nothing is no trouble")
        store.markSeen()
        #expect(store.missed == nil && store.rows.map(\.opens) == [false, false] && store.notes(isAnsweringOff: false).isEmpty)
        store.miss(term)
        await store.follow(ListSource(lists: [[session("tmux", .waiting)]]))
        #expect(store.missed == nil, "it is over")
        await store.follow(ListSource(lists: [[session("term", .working)]]))
        #expect(store.rows.map(\.opens) == [true] && asked.count == 3, "begun again it is another one")
    }

    @Test func tellsWhetherAnAgentHasASession() async {
        let store = AgentsStore {}
        #expect(store.hasSession(of: "Claude") == nil, "nobody has looked yet")
        await store.follow(ListSource(lists: [[session("a", .idle)]]))
        await store.follow(ListSource(lists: [[]], source: AgentSource(name: "Codex")))
        #expect(store.hasSession(of: "Claude") == true && store.hasSession(of: "Codex") == false && store.hasSession(of: "Other") == nil)
        await store.follow(ListSource([.failing(.unreadable)]))
        #expect(store.hasSession(of: "Claude") == nil)
        let there = AgentSource(name: "Codex", computer: "dev-vm")
        await store.follow(ListSource(lists: [[Session(id: SessionID(source: there, value: "x"), name: "x", folder: URL(filePath: "/"), activity: .working, since: .now, processID: 1)]], source: there))
        #expect(store.hasSession(of: "Codex") == false, "not on this Mac")
        await store.follow(ListSource([.nothing]))
        #expect(store.hasSession(of: "Claude") == false)
    }

    @Test func theStripNamesWhoWaitsOrHasEnded() {
        func row(_ name: String, _ activity: Session.Activity, isFinished: Bool = false, since: Double = 0) -> SessionRow { SessionRow(session: session(name, activity, since: since), isFinished: isFinished) }
        #expect(Glance(rows: [row("w", .working)])?.note == nil && Glance(rows: []) == nil)
        let waits = row("a", .waiting, since: 7)
        #expect(Glance(rows: [waits, row("e", .idle, isFinished: true)])?.note == .init(id: "waiting Claude a 7.0", title: "a", state: "Waiting", color: Palette.orange, stays: true, since: waits.session.since))
        for unknown in [0, Date.distantPast.timeIntervalSince1970] { #expect(Glance(rows: [row("a", .waiting, since: unknown)]).map { $0.note?.stays == true && $0.note?.since == nil } == true) }
        let ended = Glance(rows: [row("w", .working), row("e", .idle, isFinished: true, since: 7)])
        #expect(ended?.urgency == .ongoing && ended?.note?.title == "e" && ended?.note?.stays == false && ended?.note?.since == nil)
        #expect(ended?.note?.id != Glance(rows: [row("e", .idle, isFinished: true, since: 8)])?.note?.id, "it ends more than once")
        #expect(ended?.note?.state == "Done" && ended?.note?.color == Palette.green, "in its own colour, whatever the others do")
    }

    @Test func whoWaitsOrHasEndedLightsTheNotchUp() {
        let all = [Session.Activity.waiting, .working, .background, .idle, .unknown].map { SessionRow(session: session("a", $0, since: 7), isFinished: $0 == .idle) }
        #expect(all.map(\.happening) == [
            Happening("waiting Claude a", time: .began(7), .waiting, Palette.orange, spoken: all[0].spoken, phone: PhoneFact(.claude, .waits(nil), in: all[0].session.folder.path(percentEncoded: false))), nil, nil, Happening("finished Claude a", time: .began(7), .news, Palette.green, spoken: all[3].spoken), nil,
        ])
        #expect(SessionRow(session: session("a", .idle), isFinished: false).happening == nil)
        #expect(all.map { $0.noteID != nil } == [true, false, false, true, false])
    }

    @Test func aClickOnTheWordsOpensThatSession() async {
        var opened: [String] = [], canOpen = true
        let store = AgentsStore(hasWindow: { $0.name != "tmux" }) {}, requests = RequestStore(broker: RequestBroker(lifetime: .seconds(1))) {}
        let module = HubModule.agents(sessions: store, requests: requests, changes: ModuleChanges(), isAnsweringOff: false, open: { opened.append($0.name); return canOpen }, run: {})
        await store.follow(ListSource(lists: [[session("a", .waiting, since: 1), session("b", .waiting, since: 2), session("tmux", .waiting)]]))
        let ids = Dictionary(uniqueKeysWithValues: store.rows.map { ($0.session.name, $0.noteID!) })
        #expect(module.glance()?.notes == [ids["b"]!] && module.happenings().count == 3 && ModuleContract.breaches(of: module) == [])
        #expect(module.openNote(ids["a"]!) && opened == ["a"], "the one that was named, though another is in front by now")
        #expect(!module.openNote(ids["tmux"]!) && !module.openNote("waiting Claude a 9") && opened == ["a"], "without a window, or over")
        canOpen = false
        #expect(!module.openNote(ids["b"]!) && store.missed?.name == "b", "the page says so")
        store.markSeen()
        #expect(module.happenings().count == 3, "who waits goes on waiting")
    }

    @Test func tellsTheShellOfEveryChange() async {
        let log = Log()
        let store = AgentsStore { log.record() }
        log.record = { log.glances.append(Glance(rows: store.rows)) }
        await store.follow(ListSource(lists: [
            [session("a", .working), session("b", .working)],
            [session("a", .waiting), session("b", .working)],
            [session("a", .idle), session("b", .idle)],
        ]))
        store.markSeen()
        #expect(log.glances.map(\.?.urgency) == [.ongoing, .waiting, .news, nil])
        #expect(log.glances.map(\.?.text) == ["2", "1", "1", nil])
        #expect(log.glances.map(\.?.label) == ["2 sessions working", "1 session waiting for you", "1 session finished", nil])
        #expect(log.glances.map(\.?.words) == ["2 working", "1 waiting", "1 done", nil])
    }

    @Test(arguments: [[SessionRow.Status.idle], [.unknown], []])
    func isQuietWithNothingToTell(statuses: [SessionRow.Status]) {
        #expect(Glance(statuses) == nil)
    }

    @Test(arguments: [
        (Session.Activity.working, 59.0, "Just now"), (.working, -5, "Just now"), (.working, 119, "1 min"), (.waiting, 7300, "2 hr"),
        (.idle, 59, "Just now"), (.idle, 7300, "2 hr. ago"), (.unknown, 180, "3 min. ago"),
    ])
    func tellsTheTime(activity: Session.Activity, elapsed: Double, expected: String) {
        let row = SessionRow(session: session("a", activity, since: Date.now.timeIntervalSince1970 - elapsed), isFinished: false)
        #expect(row.time(at: .now, locale: Locale(identifier: "en_US")) == expected)
    }

    @Test func theTileSaysHowLongItHasWaited() {
        func label(_ elapsed: Double) -> String { label(since: Date.now.timeIntervalSince1970 - elapsed) }
        func label(since: Double) -> String {
            let row = SessionRow(session: session("a", .waiting, since: since), isFinished: false)
            return SessionTiles([row]).tiles(notes: [], clear: { _ in }) { _, _ in }[0].label()
        }
        #expect(!label(30).contains("min") && label(250).hasSuffix(", 4 min"))
        #expect([0, Date.distantPast.timeIntervalSince1970].map { label(since: $0) } == Array(repeating: "a, Claude is waiting for you, a", count: 2), "nobody knows since when")
    }

    /// A folder's name comes from the disk, where any character may be in it.
    @Test func aFoldersNameTurnsNothingAround() {
        let session = Session(
            id: SessionID(source: .test, value: "a"), name: "a", folder: URL(filePath: "/work/\u{2067}x/shop\u{202E}gnp\n.exe"), activity: .waiting, since: .now, processID: 1
        )
        let row = SessionRow(session: session, isFinished: false)
        #expect(row.project == "shop⟨U+202E⟩gnp⟨U+000A⟩.exe")
        #expect(SessionTiles([row]).tiles(notes: [], clear: { _ in }) { _, _ in }[0].label() == "a, Claude is waiting for you, shop⟨U+202E⟩gnp⟨U+000A⟩.exe")
    }

    @Test func putsTheSessionsOfAllSourcesTogether() async {
        let store = AgentsStore {}, other = AgentSource(name: "Another")
        store.showsIdle = true
        let stranger = Session(id: SessionID(source: other, value: "a"), name: "stranger", folder: URL(filePath: "/x"), activity: .working, since: .distantPast, processID: 2)
        await store.follow(ListSource(lists: [[session("a", .working)]]))
        await store.follow(ListSource(lists: [[stranger]], source: other))
        #expect(Set(store.rows.map(\.id)).count == 2)
        #expect(store.session(stranger.id)?.name == "stranger" && store.session(nil) == nil)
        #expect(Set(store.rows.map(\.place)) == ["a · Claude", "x · Another"])

        await store.follow(ListSource([.failing(.unreadable)])) // one that fails leaves the other alone
        #expect(store.rows.map(\.session.name) == ["stranger"] && store.rows.map(\.place) == ["x"], "whose it is goes without saying")
        #expect(store.failures.map(\.source) == [.test] && store.failures.map(\.reason) == [.unreadable])
        await store.follow(ListSource([.failing(.noAccess, showing: [session("a", .idle)])], source: .test))
        #expect(store.rows.count == 2 && store.failures.map(\.reason) == [.noAccess])
        await store.follow(ListSource([.nothing]))
        #expect(store.rows.count == 1 && store.failures.isEmpty)
    }

    @Test func oneSessionOpenTwiceIsTwoRows() async {
        let store = AgentsStore {}
        store.showsIdle = true
        let twice = [Int32(1), 2].map { Session(id: SessionID(source: .test, value: "a"), name: "a", folder: URL(filePath: "/x"), activity: .idle, since: .distantPast, processID: $0) }
        await store.follow(ListSource(lists: [twice]))
        #expect(Set(store.rows.map(\.id)).count == 2)
    }

    @Test func saysQuietlyWhatDoesNotWork() async {
        let store = AgentsStore {}
        #expect(store.notes(isAnsweringOff: false).isEmpty && store.notes(isAnsweringOff: true).map(\.words) == ["Answering could not start"])
        await store.follow(ListSource([.failing(.noAccess)]))
        await store.follow(ListSource([.failing(.unreadable)], source: AgentSource(name: "Codex")))
        #expect(store.notes(isAnsweringOff: true).map(\.words) == ["No access to some of Claude’s sessions", "Codex’s sessions cannot be read", "Answering could not start"])
    }

    @Test func saysInOneWordWhatHasBecomeOfASession() {
        let locale = Locale(identifier: "en_US"), now = Date(timeIntervalSince1970: 1_800_000_000)
        func word(_ activity: Session.Activity, isFinished: Bool = false) -> String {
            SessionRow(session: session("a", activity, since: now.timeIntervalSince1970 - 300), isFinished: isFinished).state(at: now, locale: locale)
        }
        #expect([word(.working), word(.waiting), word(.idle), word(.idle, isFinished: true), word(.background), word(.unknown)] == ["5 min", "5 min", "5 min. ago", "Done", "In background", "Unknown"])
        #expect(SessionRow.Status.finished.title == "Done", "one state, one name")
    }

    @Test func everyStatusHasASymbolThatExists() {
        for status in SessionRow.Status.allCases {
            #expect(NSImage(systemSymbolName: status.symbol, accessibilityDescription: nil) != nil, "\(status)")
        }
    }
}

@MainActor
struct SessionTilesTests {
    private func rows(_ activities: Session.Activity...) -> [SessionRow] {
        activities.enumerated().map { SessionRow(session: session("\($0)", $1), isFinished: false) }
    }
    private func ids(_ rows: [SessionRow], notes: [ListNote] = []) -> [String] { SessionTiles(rows).tiles(notes: notes, clear: { _ in }) { _, _ in }.map(\.id) }

    @Test func eachThatWaitsHasATileUpToTwo() {
        #expect(ids([]).isEmpty)
        #expect(ids(rows(.waiting)) == ["waiting Claude 0 1"])
        #expect(ids(rows(.waiting, .waiting)) == ["waiting Claude 0 1", "waiting Claude 1 1"])
        let five = SessionTiles(rows(.waiting, .waiting, .waiting, .waiting, .waiting))
        #expect(five.waiting.count == 2 && five.moreWaiting == 3)
        #expect(ids(rows(.waiting, .waiting, .waiting, .working)) == ["waiting Claude 0 1", "waiting Claude 1 1", "more waiting", "others"])
    }

    @Test func theOthersShareOneWithRoomForFour() {
        let tiles = SessionTiles(rows(.working, .working, .working, .working))
        #expect(tiles.others.count == 4 && tiles.moreOthers == 0)
        let many = SessionTiles(rows(.waiting, .working, .working, .idle, .idle, .idle, .unknown))
        #expect(many.others.map(\.session.id.value) == ["1", "2", "3"] && many.moreOthers == 3)
        #expect((0...6).map { SessionTiles.othersRoom(waiting: $0) } == [4, 3, 2, 1, 1, 1, 1], "the more wait, the less room")
        #expect(many.tiles(notes: [ListNote(words: "Answering could not start")], clear: { _ in }) { _, _ in }.last?.label() == "Sessions, 3 more, Answering could not start")
    }

    /// The hub sets those that are above all else.
    @Test func theListIsCalledForOnlyWhileItTellsOfOneThatWasStopped() {
        func called(_ rows: [SessionRow], resting: Int = 0) -> [Bool] { SessionTiles(rows, resting: resting).tiles(notes: [], clear: { _ in }) { _, _ in }.map(\.isCalledFor) }
        func ended(_ cause: StopCause?, isNews: Bool) -> [SessionRow] { [SessionRow(session: session("s", .idle), finished: FinishedTurn(ended: .now, isNews: isNews, cause: cause))] }
        #expect(called(rows(.waiting, .waiting, .waiting, .working)) == [true, true, true, false] && called(rows(.waiting), resting: 2) == [true, false])
        #expect(called(ended(.other, isNews: true)) == [true] && called(ended(.other, isNews: false)) == [false] && called(ended(nil, isNews: true)) == [false])
    }

    @Test func restingOnesDoNotCrowdOutTheLiving() async {
        let store = AgentsStore {}
        let resting = (0..<9).map { session("idle \($0)", .idle, since: 100) }
        await store.follow(ListSource(lists: [resting + [session("alive", .working, since: 1)]]))
        #expect(SessionTiles(store.rows).others.first?.session.name == "alive")
    }

    /// They are hidden, and yet it is said that they are there.
    @Test func theOnesThatRestAreCounted() {
        func label(_ shown: [SessionRow], _ resting: Int) -> [String] { SessionTiles(shown, resting: resting).tiles(notes: [], clear: { _ in }) { _, _ in }.map { "\($0.id): \($0.label())" } }
        #expect(label([], 0) == [] && label([], 1) == ["resting: 1 idle session"] && label([], 3) == ["resting: 3 idle sessions"])
        #expect(label(rows(.working), 3) == ["others: Sessions, 3 idle"])
        #expect(label(rows(.working, .working, .working, .working, .working), 3) == ["others: Sessions, 1 more, 3 idle"])
        #expect(label(rows(.waiting), 3).last == "resting: 3 idle sessions")
        #expect(SessionTiles([], resting: 3).tiles(notes: [ListNote(words: "Answering could not start")], clear: { _ in }) { _, _ in }.map(\.id) == ["others"])
    }

    @Test func aNoteIsSeenEvenWhenNothingElseIsThere() {
        #expect(ids([], notes: [ListNote(words: "Claude’s sessions cannot be read")]) == ["others"])
        let tile = SessionTiles(rows(.waiting)).tiles(notes: [ListNote(words: "Answering could not start")], clear: { _ in }) { _, _ in }[1]
        #expect(tile.id == "others" && tile.label() == "Sessions, Answering could not start")
    }

    @Test func aTileSaysWhoWaits() {
        let row = SessionRow(session: session("0", .waiting, since: Date.now.timeIntervalSince1970), isFinished: false)
        let tile = SessionTiles([row]).tiles(notes: [], clear: { _ in }) { _, _ in }[0]
        #expect(tile.label() == "0, Claude is waiting for you, 0" && tile.tint == .waiting)
    }

    @Test func keepsTheContractInEachState() async {
        for lists in [[], [session("a", .waiting)], (0..<7).map { session("\($0)", .waiting) }, (0..<7).map { session("\($0)", .working) }] {
            for isAnsweringOff in [false, true] {
                let desk = Desk()
                desk.isAnsweringOff = isAnsweringOff
                await desk.sessions.follow(ListSource(lists: [lists]))
                #expect(ModuleContract.breaches(of: desk.module()).isEmpty)
                #expect(desk.hub().tiles.isEmpty == lists.isEmpty, "answering that is off makes no tile of its own")
            }
        }
        let desk = Desk()
        await desk.sessions.follow(ListSource([.failing(.unreadable)]))
        #expect(ModuleContract.breaches(of: desk.module()).isEmpty && desk.hub().tiles.map(\.tile.id) == ["others"])
        await desk.ask()
        #expect(await desk.isFront(desk.store.front?.id) && ModuleContract.breaches(of: desk.module()).isEmpty)
    }

    @Test func wordsCanBeReadOnItsTiles() {
        for status in SessionRow.Status.allCases where status != .waiting {
            #expect(Contrast.least(status.color, on: SessionPage.tint) >= Contrast.enough, "\(status)")
        }
        #expect(Contrast.leastQuiet(on: SessionPage.tint) >= Contrast.enough)
    }

    @Test func aCardLooksLikeWhatItWants() {
        func symbol(_ kind: CardFace.Kind) -> String {
            CardFace(id: RequestID(), request: PermissionRequest(source: .test, sessionID: nil, folder: nil, tool: nil, parts: []), kind: kind).look.symbol
        }
        let hand = SessionRow.Status.waiting.symbol
        #expect(symbol(.request(deadline: .now)) == hand && symbol(.sending(deadline: .now)) == hand && symbol(.notice(.tooLong)) == hand)
        #expect(symbol(.notice(.checkInAgent)) == "exclamationmark" && symbol(.unconfirmed(isCertain: true)) == "exclamationmark")
    }
}
