@testable import Activities
import Testing

struct ActivityTests {
    @Test func needsAnIdAndATitle() {
        #expect(Activity(id: " ", title: "a") == nil && Activity(id: "a", title: "\n ") == nil)
        #expect(Activity(id: "a", title: " b ")?.title == "b")
    }

    @Test func textIsCutAndSpelledOut() throws {
        let long = String(repeating: "x", count: 500), made = try #require(Activity(id: "a", title: long, detail: long, values: [(long, long)], buttons: [(long, long)]))
        #expect(made.title.count == 80 && made.title.hasSuffix("…") && made.detail?.count == 120)
        #expect(made.values[0].name.count == 20 && made.values[0].text.count == 24 && made.buttons[0].title.count == 16 && made.buttons[0].id.count == 64)
        #expect(Activity(id: "a", title: "a\u{202E}b\nc")?.title == "a⟨U+202E⟩b⟨U+000A⟩c")
        #expect(Activity(id: "a", title: String(repeating: "x", count: 80))?.title.count == 80)
        #expect(Activity(id: "a", title: "b", detail: " ")?.detail == nil)
    }

    @Test(arguments: [(0.4, 0.4), (-1, 0), (7, 1), (.nan, nil), (.infinity, nil)] as [(Double, Double?)])
    func progressIsAShare(given: Double, taken: Double?) { #expect(Activity(id: "a", title: "b", progress: given)?.progress == taken) }

    @Test func listsAreShort() throws {
        let made = try #require(Activity(id: "a", title: "b", values: [("", "1"), ("2", ""), ("3", "3"), ("4", "4")], buttons: [("a", "A"), ("a", "B"), ("", "C"), ("d", ""), ("e", "E"), ("f", "F")]))
        #expect(made.values.map(\.name) == ["3"]) // of the first three
        #expect(made.buttons.map(\.id) == ["a", "e"] && made.buttons[0].title == "A")
    }

    @Test(arguments: [("hammer.fill", true), ("4k.tv", true), ("a b", false), ("é", false), (String(repeating: "a", count: 61), false)])
    func aSymbolIsAPlainName(name: String, isTaken: Bool) { #expect((Activity(id: "a", title: "b", symbol: name)?.symbol != nil) == isTaken) }

    @Test func aNameIsNeverTakenForASignature() throws {
        let signed = Client.signed(team: "TEAM", identifier: "org.x", name: "X"), named = try #require(Client.named("TEAM.org.x"))
        #expect(signed.isVerified && !named.isVerified && signed.id != named.id && named.id != Client.named("signed:TEAM.org.x")?.id && signed.id != Client.named("signed:TEAM.org.x")?.id)
        #expect(Client.signed(team: "T", identifier: "org.x", name: " ").name == "org.x")
        #expect(Client.named("  ") == nil)
    }
}

struct ActivityBoardTests {
    private let start = ContinuousClock.now
    private let one = Client.named("one")!, two = Client.named("two")!
    private func activity(_ id: String, _ state: Activity.State = .working, _ progress: Double? = nil) -> Activity { Activity(id: id, title: id, state: state, progress: progress)! }

    @Test func whatMattersComesFirstAndNothingMovesWhileItGoesOn() {
        var board = ActivityBoard()
        for (id, state) in [("w1", .working), ("f", .finished), ("x", .failed)] as [(String, Activity.State)] { do { let took = board.show(activity(id, state), of: one, for: .seconds(60), at: start); #expect(took) } }
        for (id, state) in [("w2", .working), ("q", .waiting)] as [(String, Activity.State)] { do { let took = board.show(activity(id, state), of: two, for: .seconds(60), at: start); #expect(took) } }
        #expect(board.entries.map(\.activity.id) == ["q", "x", "w2", "w1", "f"])
        do { let took = board.show(activity("w1", .working, 0.5), of: one, for: .seconds(60), at: start); #expect(took) }
        #expect(board.entries.map(\.activity.id) == ["q", "x", "w2", "w1", "f"] && board.entries[3].activity.progress == 0.5)
        board.show(activity("f"), of: one, for: .seconds(60), at: start)
        #expect(board.entries.map(\.activity.id) == ["q", "x", "f", "w2", "w1"])
    }

    @Test func thereIsRoomForSoMany() {
        var board = ActivityBoard()
        for index in 0..<3 { do { let took = board.show(activity("\(index)"), of: one, for: .seconds(60), at: start); #expect(took) } }
        let fourth = board.show(activity("3"), of: one, for: .seconds(60), at: start), again = board.show(activity("2", .failed), of: one, for: .seconds(60), at: start)
        #expect(!fourth && again)
        for index in 0..<5 { do { let took = board.show(activity("a"), of: .named("c\(index)")!, for: .seconds(60), at: start); #expect(took) } }
        let ninth = board.show(activity("a"), of: two, for: .seconds(60), at: start)
        #expect(!ninth && board.entries.count == 8)
        let after = board.show(activity("a"), of: two, for: .seconds(60), at: start + .seconds(61))
        #expect(after, "the others are over")
    }

    @Test func eachEndsByItself() {
        var board = ActivityBoard()
        #expect(board.nextEnd == nil)
        board.show(activity("a"), of: one, for: .zero, at: start)
        board.show(activity("b"), of: one, for: .seconds(99_999), at: start)
        #expect(board.nextEnd == start + .seconds(1))
        board.removeEnded(at: start + .seconds(1))
        #expect(board.entries.map(\.activity.id) == ["b"] && board.nextEnd == start + .seconds(3600))
        board.end("b", of: two)
        #expect(board.entries.count == 1)
        board.end("b", of: one)
        #expect(board.entries.isEmpty)
        board.show(activity("a"), of: one, for: .seconds(5), at: start); board.show(activity("a"), of: two, for: .seconds(5), at: start)
        board.removeAll(of: one)
        #expect(board.entries.map(\.client) == [two])
    }

    @Test func whatIsNewIsNotSeen() {
        var board = ActivityBoard()
        board.show(activity("a"), of: one, for: .seconds(60), at: start)
        board.markSeen()
        board.show(activity("a", .working, 1), of: one, for: .seconds(60), at: start)
        #expect(board.entries[0].isSeen)
        board.show(activity("a", .finished), of: one, for: .seconds(60), at: start)
        #expect(!board.entries[0].isSeen)
    }

    @Test func oneThatTalksTooMuchIsNotHeard() {
        var board = ActivityBoard()
        for _ in 0..<10 { do { let took = board.hears(one, at: start); #expect(took) } }
        let early = board.hears(one, at: start + .milliseconds(999)), other = board.hears(two, at: start), later = board.hears(one, at: start + .seconds(1))
        #expect(!early && other && later)
    }
}
