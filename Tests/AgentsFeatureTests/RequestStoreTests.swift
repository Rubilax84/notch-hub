@testable import AgentsFeature
import Core
import AppKit
import Foundation
@testable import HubKit
@testable import NotchShell
import PhoneWords
import SwiftUI
import Testing
import TestSupport

struct ClickGateTests {
    private let a = RequestID(), b = RequestID()
    private let start = ContinuousClock.now
    private func at(_ milliseconds: Int) -> ContinuousClock.Instant { start + .milliseconds(milliseconds) }

    @Test func aClickCountsWhenItBeganAndEndedOnOneCard() {
        var gate = ClickGate<RequestID>()
        gate.pressed(on: a, at: start)
        let first = gate.takesClick(on: a, at: start), second = gate.takesClick(on: b, at: start)
        #expect(first && second) // the second is without a mouse: the keyboard
        gate.pressed(on: a, at: start)
        let onAnother = gate.takesClick(on: b, at: start)
        #expect(!onAnother)
    }

    @Test(arguments: [(0, false), (399, false), (400, true)])
    func buttonsAreDeadAfterAChange(pressedAt: Int, counts: Bool) {
        var gate = ClickGate<RequestID>()
        gate.changed(at: start)
        gate.pressed(on: a, at: at(pressedAt))
        let taken = gate.takesClick(on: a, at: at(1000)) // however long it was held
        #expect(taken == counts)
    }

    @Test(arguments: [(399, false), (400, true)])
    func theKeyboardWaitsToo(time: Int, counts: Bool) {
        var gate = ClickGate<RequestID>()
        gate.changed(at: start)
        let taken = gate.takesClick(on: a, at: at(time))
        #expect(taken == counts)
    }

    @Test func aChangeUnderAHeldButtonSpoilsThePress() {
        var gate = ClickGate<RequestID>()
        gate.pressed(on: a, at: start)
        gate.changed(at: at(10))
        let taken = gate.takesClick(on: a, at: at(5000))
        #expect(!taken)
    }

    @Test func aPressThatWasNoClickIsForgotten() {
        var gate = ClickGate<RequestID>()
        gate.pressed(on: a, at: start)
        gate.pressEnded()
        let taken = gate.takesClick(on: b, at: start)
        #expect(taken)
    }
}

@MainActor @Suite(.timeLimit(.minutes(1)))
struct RequestStoreTests {
    private let desk = Desk()
    private var store: RequestStore { desk.store }

    /// In front, read to the end, and its buttons alive.
    private func ready(_ id: RequestID) async {
        #expect(await desk.isFront(id))
        store.reachedEnd(of: id)
        desk.pass()
    }

    /// The broker tells of each request by itself: that one is in front says nothing of the next.
    private func waiting(_ count: Int) async { #expect(await eventually { store.count == count }) }

    @Test(arguments: [(true, Answer.allow), (false, .deny)])
    func anAnswerGoesOutAndTheCardGoes(allows: Bool, answer: Answer) async {
        let reply = FakeReply(), id = await desk.ask(reply: reply)
        await ready(id)
        desk.press(allows ? .allow : .deny, id)
        guard case .sending = store.front?.kind else { Issue.record("no card while the answer is on its way"); return }
        #expect(await desk.isFront(nil))
        #expect(reply.sent == [answer] && store.count == 0 && desk.waits.isEmpty)
    }

    @Test func nothingIsAllowedBeforeItsEndWasShown() async {
        let reply = FakeReply(), id = await desk.ask(reply: reply)
        #expect(await desk.isFront(id))
        desk.pass()
        store.reachedEnd(of: RequestID()) // of another one
        desk.press(.allow, id)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(reply.sent.isEmpty && store.front?.id == id && !store.isRead)
        desk.press(.deny, id) // to deny, a glance is enough
        #expect(await desk.isFront(nil))
        #expect(reply.sent == [.deny])
    }

    @Test func theNextCardHasToBeReadAnew() async {
        let a = await desk.ask(), b = await desk.ask()
        await waiting(2)
        await ready(a)
        #expect(store.isRead && store.count == 2)
        desk.press(.leave, a)
        #expect(store.front?.id == b && !store.isRead && store.count == 1)
    }

    @Test func aClickMeantForOneCardNeverAnswersAnother() async {
        let first = FakeReply(), second = FakeReply()
        let a = await desk.ask(reply: first), b = await desk.ask(reply: second)
        await waiting(2)
        await ready(a)
        store.pressed(on: a)
        await desk.broker.leaveToAgent(a) // ends while the button is held
        #expect(await desk.isFront(b))
        store.reachedEnd(of: b)
        desk.pass(.seconds(5))
        store.click(.allow, on: b)
        store.click(.allow, on: a)
        store.pressEnded()
        // Pressed at once on the new card.
        await desk.broker.leaveToAgent(b)
        let c = await desk.ask(reply: second)
        #expect(await desk.isFront(c))
        store.reachedEnd(of: c)
        desk.press(.allow, c)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(first.sent.isEmpty && second.sent.isEmpty && store.front?.id == c)
    }

    @Test func aMoveUnderThePointerMakesTheButtonsDead() async {
        let reply = FakeReply(), id = await desk.ask(reply: reply)
        await ready(id)
        store.moved()
        desk.press(.deny, id)
        #expect(store.front?.id == id && reply.sent.isEmpty)
        if case .sending = store.front?.kind { Issue.record("answered") }
        desk.pass()
        desk.press(.deny, id)
        #expect(await desk.isFront(nil))
        #expect(reply.sent == [.deny])
    }

    @Test func aCardThatTurnsIntoANoticeLosesItsButtonsAndMakesThemDead() async {
        let reply = FakeReply(), id = await desk.ask(reply: reply)
        await ready(id)
        let session = { (activity: Session.Activity) in
            Session(id: SessionID(source: .test, value: "s"), name: "", folder: URL(filePath: "/"), activity: activity, since: .now + 1, processID: 1)
        }
        await desk.broker.update([session(.waiting)], of: .test)
        await desk.broker.update([session(.working)], of: .test)
        #expect(await eventually { store.front?.kind == .notice(.checkInAgent) })
        desk.press(.leave, id)
        #expect(store.front != nil) // still dead
        desk.pass()
        desk.press(.allow, id)
        desk.press(.deny, id)
        #expect(store.front?.kind == .notice(.checkInAgent) && reply.sent.isEmpty)
        desk.press(.leave, id)
        #expect(store.front == nil)
    }

    @Test(arguments: [(Delivery.gone, true), (.uncertain, false)])
    func anAnswerThatMayNotHaveArrivedIsNotPassedOverInSilence(delivery: Delivery, isCertain: Bool) async {
        let id = await desk.ask(reply: FakeReply(delivery)), next = await desk.ask()
        await waiting(2)
        await ready(id)
        desk.press(.allow, id)
        #expect(await eventually { desk.waits == [.seconds(8)] })
        #expect(store.front?.id == next && store.count == 2) // it hides nobody who can still be answered
        desk.press(.leave, next)
        #expect(store.front?.id == next) // the card has changed under the pointer
        desk.wake() // nobody can have read it there: it stands for as long again
        #expect(await eventually { desk.waits.count == 2 })
        desk.pass()
        desk.press(.leave, next)
        #expect(store.front?.id == id && store.front?.kind == .unconfirmed(isCertain: isCertain))
        desk.wake()
        #expect(await desk.isFront(nil))
    }

    @Test func aWarningNobodyReadsGoesByItself() async {
        let id = await desk.ask(reply: FakeReply(.uncertain))
        await ready(id)
        desk.press(.deny, id)
        #expect(await eventually { desk.waits.count == 1 })
        #expect(store.front?.kind == .unconfirmed(isCertain: false))
        desk.wake()
        #expect(await desk.isFront(nil))
    }

    @Test func aRequestThatEndedMeanwhileSaysSo() async {
        let id = await desk.ask()
        await ready(id)
        store.pressed(on: id)
        // Over at the broker, and the news of it is still on its way here.
        async let over: Void = desk.broker.leaveToAgent(id)
        store.click(.allow, on: id)
        await over
        #expect(await eventually { store.front == nil || store.front?.kind == .unconfirmed(isCertain: true) })
    }

    @Test(arguments: [true, false])
    func openingASessionTakesTheCardAwayOnlyWhenItWorked(works: Bool) async {
        let id = await desk.ask(obstacle: .needsMoreThanYesOrNo)
        await ready(id)
        desk.press(.open { works }, id)
        #expect((store.front == nil) == works)
        #expect(await eventually { await cards().isEmpty == works })
    }

    private func cards() async -> [RequestCard] {
        var iterator = await desk.broker.snapshots().makeAsyncIterator()
        return await iterator.next() ?? []
    }

    @Test func leavingItToTheAgentLetsItGo() async {
        let reply = FakeReply(), id = await desk.ask(reply: reply)
        #expect(await desk.isFront(id))
        desk.pass()
        desk.press(.leave, id)
        #expect(store.front == nil) // at once
        #expect(await eventually { reply.isReleased })
        #expect(reply.sent.isEmpty)
    }

    /// A list the broker sent before it heard of the answer must not bring the card back.
    @Test func anOldListDoesNotBringACardBack() async {
        let id = await desk.ask()
        await ready(id)
        var fronts: [RequestID?] = []
        desk.changes.listener = { [desk] in fronts.append(desk.store.front?.id) }
        async let other = desk.ask()
        desk.press(.leave, id)
        let next = await other
        #expect(await desk.isFront(next))
        #expect(!fronts.contains(id))
    }

    @Test func theFrontCardStaysInFront() async {
        let a = await desk.ask()
        #expect(await desk.isFront(a))
        store.reachedEnd(of: a)
        desk.pass()
        _ = await desk.ask()
        _ = await desk.ask()
        #expect(await eventually { store.count == 3 })
        #expect(store.front?.id == a && store.isRead)
        desk.press(.deny, a) // nothing has moved: the button is alive
        #expect(await eventually { store.count == 2 })
    }

    @Test func tellsTheShellOnlyThatSomethingIsAsked() async throws {
        await desk.know()
        let hub = desk.hub()
        #expect(hub.signal.attention == nil && hub.signal.glance?.text == "1")
        let a = await desk.ask("rm -rf secret", tool: "Bash")
        #expect(await desk.isFront(a))
        var expected = Attention(id: a.value, title: "Permission", announcement: "Claude asks for permission", spoken: store.front?.spoken, phone: PhoneFact(.claude, .waits(.command), in: "~/work/shop", titled: "Checkout tests"))
        expected.spoken?.subject = "agents Claude s"
        #expect(hub.signal.attention == expected && hub.signal.attention?.spoken?.phrase()?.named == "Claude is asking to delete files, in shop.")
        _ = await desk.ask()
        #expect(await eventually { store.count == 2 })
        #expect(hub.signal.attention?.detail == "1 of 2")
    }

    @Test(arguments: [Session.Activity.waiting, .working, .idle, .unknown])
    func isAModuleTheHubCanRelyOn(activity: Session.Activity) async {
        let module = desk.module()
        #expect(ModuleContract.breaches(of: module).isEmpty)
        await desk.know(activity)
        #expect(ModuleContract.breaches(of: module).isEmpty)
        #expect(await desk.isFront(await desk.ask()))
        #expect(ModuleContract.breaches(of: module).isEmpty)
    }
}

struct CardWordsTests {
    private let kinds: [CardFace.Kind] = [
        .request(deadline: .now), .sending(deadline: .now), .notice(.needsMoreThanYesOrNo), .notice(.unreadable), .notice(.tooLong),
        .notice(.unprovenClient), .notice(.notAllTold), .notice(.checkInAgent), .unconfirmed(isCertain: true), .unconfirmed(isCertain: false), .notice(.timeIsUp),
    ]

    private func face(_ kind: CardFace.Kind, tool: String? = "Bash") -> CardFace {
        CardFace(id: RequestID(), request: PermissionRequest(source: .test, sessionID: "s", folder: "/secret", tool: tool, parts: [.init(label: "command", text: "secret")]), kind: kind)
    }

    @Test func neverClaimsThatSomethingWasAllowed() {
        for kind in kinds {
            let face = face(kind)
            for words in [face.heading, face.announcement, face.title, face.explanation ?? ""] {
                #expect(!words.localizedCaseInsensitiveContains("allowed") && !words.contains("secret"), "\(words)")
            }
        }
    }

    @Test func onlyARequestHasNothingToExplain() {
        #expect(kinds.map { face($0).explanation == nil } == [true, true] + Array(repeating: false, count: 9))
        #expect(Set(kinds.compactMap { face($0).explanation }).count == 9)
        #expect(kinds.map { face($0).announcement == "Check in Claude" } == Array(repeating: false, count: 7) + [true, true, true, false])
        #expect(face(.notice(.timeIsUp)).announcement == "Answer in Claude" && face(.notice(.timeIsUp)).explanation?.hasSuffix("Answer in Claude.") == true)
    }

    @Test func aToolsNameIsAlwaysShownInFull() {
        let kind = CardFace.Kind.request(deadline: .now)
        let long = String(repeating: "t", count: CardFace.longestTool + 1)
        #expect(face(kind).title == "Claude asks to use Bash" && face(kind).parts.map(\.label) == ["command"])
        #expect(face(kind, tool: String(long.dropLast())).title.contains(long.dropLast()))
        #expect(face(kind, tool: long).title == "Claude asks for permission")
        #expect(face(kind, tool: long).parts.first == .init(label: "tool", text: long) && face(kind, tool: long).parts.count == 2)
        #expect(face(kind, tool: nil).title == "Claude asks for permission" && face(kind, tool: nil).parts.count == 1)
        // A title would turn it around, or show its gap as one between words.
        for name in ["mcp__\u{5D0}__\u{5D1}", "Read Bash", "Read⟨U+000A⟩Bash"] as [String] {
            #expect(face(kind, tool: name).title == "Claude asks for permission" && face(kind, tool: name).parts.first == .init(label: "tool", text: name))
        }
    }

    @Test func theFolderIsAlwaysShownInFull() {
        func face(_ folder: String?) -> CardFace {
            CardFace(id: RequestID(), request: PermissionRequest(source: .test, sessionID: "s", folder: folder, tool: "Bash", parts: [.init(label: "command", text: "ls")]), kind: .request(deadline: .now))
        }
        let fits = "/" + String(repeating: "f", count: Int(CardFace.longestFolder) - 1), long = fits + "f"
        #expect(face("~/work/shop").folder == "~/work/shop" && face("~/work/shop").parts.count == 1)
        #expect(face(fits).folder == fits && face(fits).parts.count == 1)
        #expect(face(long).folder == nil && face(long).parts == [.init(label: "folder", text: long), .init(label: "command", text: "ls")])
        #expect(face(nil).folder == nil && face(nil).parts.count == 1)
        // Few characters can need much room: 158 of these pushed the buttons out of the window.
        for wide in ["/" + String(repeating: "\u{FDFD}", count: 40), "/" + String(repeating: "\u{1100}", count: 2000)] {
            #expect(wide.count <= Int(CardFace.longestFolder) && face(wide).folder == nil && face(wide).parts.first == .init(label: "folder", text: wide))
        }
    }

    @Test func titlesTellWhatIsAskedOrWas() {
        #expect(kinds.map { face($0).title } == [
            "Claude asks to use Bash", "Claude asks to use Bash", "Claude has a question for you", "Claude asks to use Bash", "Claude asks to use Bash",
            "Claude asks to use Bash", "Claude asks to use Bash", "Claude asked to use Bash", "Claude asked to use Bash", "Claude asked to use Bash",
            "Claude asks to use Bash",
        ])
        #expect(face(.notice(.checkInAgent), tool: nil).title == "Claude asked for permission")
    }

    /// Never more than there is, and no seconds before the last minute.
    @Test(arguments: [
        (-3.0, "0 s left", "0 seconds left"), (0, "0 s left", "0 seconds left"), (0.2, "1 s left", "1 second left"), (1, "1 s left", "1 second left"), (59.4, "60 s left", "60 seconds left"),
        (60, "60 s left", "60 seconds left"), (60.1, "1 min left", "1 minute left"), (119.9, "1 min left", "1 minute left"), (120, "2 min left", "2 minutes left"),
        (599.9, "9 min left", "9 minutes left"), (600, "10 min left", "10 minutes left"),
    ])
    func tellsTheTimeLeft(left: Double, written: String, spoken: String) {
        let now = ContinuousClock.now, remaining = Remaining(until: now + .seconds(left), from: now)
        #expect(remaining.written == written && remaining.spoken == spoken)
    }

    /// Between two of its moments nothing changes, so nothing is drawn, and at each of them something does.
    @Test(arguments: [(599.9, 70), (600, 71), (130, 63), (120, 63), (90, 62), (60, 62), (20.5, 22), (0, 1), (-5, 1)])
    func isDrawnOnlyWhenItSaysSomethingElse(left: Double, count: Int) {
        let now = ContinuousClock.now, date = Date(timeIntervalSince1970: 1000), deadline = now + .seconds(left)
        let all = Remaining.changes(until: deadline, from: now, date: date), changes = all.dropLast()
        #expect(all.last == .distantFuture, "at the end of its list SwiftUI would draw without end")
        #expect(changes.first == date && all == all.sorted() && changes.count == count)
        let words = { (date: Date, early: Double) in Remaining(until: deadline, from: now + .seconds(date.timeIntervalSince1970 - 1000 - early)) }
        for (one, next) in zip(changes, changes.dropFirst()) where next > one.addingTimeInterval(0.03) { #expect(words(one, 0) == words(next, 0.03), "nothing in between") }
        if left > 0 { #expect(words(changes.last!, 0) == .seconds(0)) }
        for (one, next) in zip(changes.dropFirst(), changes.dropFirst(2)) { #expect(words(one, 0) != words(next, 0)) }
    }
}

@MainActor
struct WholeTextTests {
    @Test func onlyALongRunMayBeBrokenAnywhere() {
        let short = "Claude asks to use  Bash "
        #expect(WholeText.breakable(short) == short && WholeText.breakable("").isEmpty)
        let long = String(repeating: "a", count: 21)
        #expect(WholeText.breakable("x \(long) y") == "x a\(String(repeating: "\u{200B}a", count: 20)) y")
        #expect(WholeText.breakable(String(long.dropLast())) == long.dropLast())
        for text in [short, long, "e\u{301}🙂👨‍👩‍👧" + long] {
            #expect(WholeText.breakable(text).unicodeScalars.filter { $0 != "\u{200B}" }.elementsEqual(text.unicodeScalars))
        }
    }

    private func picture(_ view: some View) throws -> Data {
        let renderer = ImageRenderer(content: view.font(.system(.callout, design: .monospaced)).foregroundStyle(.black).fixedSize(horizontal: false, vertical: true).frame(width: 356, alignment: .leading))
        let image = try #require(renderer.cgImage)
        return try #require(NSBitmapImageRep(cgImage: image).tiffRepresentation)
    }

    /// Broken by hand after so many characters, where the text would break by itself.
    private func isBrokenCleanly(_ view: some View, _ text: String) throws -> Bool {
        let drawn = try picture(view)
        return try (40...52).contains { length in
            let lines = stride(from: 0, to: text.count, by: length).map { String(text.dropFirst($0).prefix(length)) }
            return try picture(Text(verbatim: lines.joined(separator: "\n"))) == drawn
        }
    }

    @Test func aBrokenWordGetsNoHyphen() throws {
        let text = String(repeating: "mcp__server__tool", count: 4)
        #expect(try isBrokenCleanly(WholeText(text), text))
        #expect(try !isBrokenCleanly(Text(verbatim: text), text), "plain text adds no hyphen any more: breakable() is not needed")
    }
}
