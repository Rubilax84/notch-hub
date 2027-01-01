@testable import Announcing
import Speech
import SpokenWords
import Testing
import TestSupport

/// Time passes only when a test says so, and nobody makes a sound.
@MainActor
final class Stage {
    let voice = FakeVoice(), room = FakeRoom(), clock = TestClock()
    var choices = Announcer.Choices(topics: [.needed, .failed, .done, Spoken.Topic(rawValue: "load")], saysNames: true)
    private(set) lazy var announcer = Announcer(voice, room, time: .init(now: { [clock] in clock.now }, sleep: { [clock] in try? await clock.sleep(until: $0, tolerance: nil) })) { [weak self] in self?.choices ?? .init(topics: [], saysNames: true) }
    private var all: [Telling] = []

    /// Until it waits for the time, for the voice or for nothing.
    func settle() async { _ = await eventually { announcer.isResting || clock.sleeping > 0 || voice.isHeld } }

    /// These have come to be so, beside what is so already.
    func happen(_ new: Telling..., isSeen: Bool = false) async {
        all = all.filter { old in !new.contains { $0.id == old.id } } + new
        announcer.hear(new.filter { !$0.isCard }, of: all, isSeen: isSeen)
        await settle()
    }

    /// They are so no more.
    func end(_ ids: String...) async {
        all.removeAll { ids.contains($0.id) }
        announcer.hear([], of: all, isSeen: false)
        await settle()
    }

    func pass(_ seconds: Double) async {
        clock.advance(by: .milliseconds(Int((seconds * 1000).rounded())))
        await settle()
    }

    func goOn() async {
        voice.goOn()
        await settle()
    }

    func hush() async {
        announcer.hush()
        await settle()
    }
}

extension Spoken.Crowd { static let agents = Spoken.Crowd(one: "agent needs you", many: "agents need you") }

@MainActor
func telling(
    _ id: String, _ words: String? = nil, _ topic: Spoken.Topic = .done, of subject: String? = nil, crowd: Spoken.Crowd? = nil, weight: Int = 0, gather: @escaping @MainActor @Sendable () -> Void = {}
) -> Telling {
    .happening(id, Spoken(topic, of: subject, crowd: crowd, gather: gather) { SpokenPhrase(words ?? id, "in shop") }, weight: weight)
}

@MainActor
func card(_ id: String, _ words: String, of subject: String? = nil) -> Telling { .card(id, Spoken(.needed, of: subject, crowd: .agents) { SpokenPhrase(words, "in shop") }) }

@MainActor @Suite(.timeLimit(.minutes(1)))
struct AnnouncerTests {
    private let stage = Stage()
    private var voice: FakeVoice { stage.voice }

    // MARK: When

    @Test func whatHappensIsSaidAfterAMomentAndWithWhatIsKnownByThen() async {
        final class Known { var holder = "Nobody", gathered = 0 }
        let known = Known()
        await stage.happen(.happening("load", Spoken(Spoken.Topic(rawValue: "load"), gather: { known.gathered += 1 }) { SpokenPhrase(known.holder, nil) }, weight: 1))
        #expect(known.gathered == 1 && stage.room.asked == 0 && stage.clock.sleeping == 1, "nobody is asked before there is something to say")
        await stage.pass(0.79)
        #expect(voice.made == [])
        known.holder = "Chrome"
        await stage.pass(0.01)
        #expect(voice.said == ["Chrome."] && stage.announcer.isResting && stage.clock.sleeping == 0 && known.gathered == 1)
    }

    @Test func aChangeDoesNotStartTheWaitAnew() async {
        await stage.happen(telling("A"))
        await stage.pass(0.5)
        await stage.happen(telling("A"))
        await stage.happen(telling("B", nil, .failed))
        await stage.pass(0.3)
        #expect(voice.said == ["A, in shop."])
    }

    /// Two turns of one session, one right after the other, are one thing to say.
    @Test func whatComesAgainBeforeItIsSaidIsSaidOnce() async {
        await stage.happen(telling("A", nil, .needed))
        await stage.happen(telling("A", nil, .needed))
        await stage.pass(0.8)
        #expect(voice.made == ["A, in shop."])
    }

    @Test func whatIsOverByThenIsNotSaid() async {
        await stage.happen(telling("A"))
        await stage.pass(0.7)
        await stage.end("A")
        await stage.pass(5)
        #expect(voice.made == [] && stage.announcer.isResting)
    }

    @Test func whatIsOverBeforeItIsReadyIsNotSaid() async {
        voice.holdsMaking = true
        await stage.happen(telling("A"))
        await stage.pass(0.8)
        #expect(voice.made.count == 1 && voice.isHeld)
        await stage.end("A")
        #expect(voice.begun == [] && stage.announcer.isResting && !voice.isHeld)
    }

    @Test func aCardIsSaidAtOnce() async {
        await stage.happen(card("c", "Claude wants to run a command"))
        #expect(voice.said == ["Claude wants to run a command, in shop."])
        await stage.happen(card("c", "Claude wants to run a command"))
        await stage.end("c")
        await stage.happen(card("c", "Claude wants to run a command"))
        #expect(voice.said.count == 1, "it had only gone behind another")
    }

    @Test func aRequestThatIsAnsweredBeforeItIsReadyIsNotSaid() async {
        voice.holdsMaking = true
        await stage.happen(card("c", "Claude asks"))
        await stage.end("c")
        #expect(voice.made.count == 1 && voice.begun == [] && stage.announcer.isResting)
    }

    /// Nobody cancels it there: it was made in the same moment.
    @Test func atReadyItIsLookedAtOnceMore() async {
        stage.room.onAsked = { [stage] in if $0 == 2 { stage.choices.topics = [] } }
        await stage.happen(card("c", "Claude asks"))
        #expect(voice.made.count == 1 && voice.begun == [])
    }

    @Test func anAnswerEndsWhatIsSaidOfTheRequest() async {
        voice.holdsPlaying = true
        await stage.happen(card("c", "Claude asks"), telling("A"))
        #expect(voice.isHeld)
        await stage.end("A")
        #expect(voice.isHeld)
        await stage.end("c")
        #expect(!voice.isHeld && voice.said == [] && voice.begun.count == 1)
    }

    @Test func whatIsOverWhileItIsSaidIsSaidToItsEnd() async {
        voice.holdsPlaying = true
        await stage.happen(telling("A"))
        await stage.pass(0.8)
        await stage.end("A")
        #expect(voice.isHeld)
        await stage.goOn()
        #expect(voice.said.count == 1)
    }

    @Test(arguments: [(2.4, 0), (2.5, 1)]) func rightAfterAClickInTheHubTheNextCardIsNotSaid(seconds: Double, count: Int) async {
        stage.announcer.clicked()
        await stage.pass(seconds)
        await stage.happen(card("c", "Claude asks"))
        #expect(voice.said.count == count)
        await stage.pass(5)
        await stage.happen(telling("B"))
        #expect(voice.said.count == count, "nor later")
    }

    @Test func aClickDoesNotSilenceWhatHappensElsewhere() async {
        stage.announcer.clicked()
        await stage.happen(telling("A"))
        await stage.pass(0.8)
        #expect(voice.said.count == 1)
    }

    @Test(arguments: [(4.9, 1), (5.0, 0)]) func whatIsOldIsNotSaid(seconds: Double, count: Int) async {
        voice.holdsPlaying = true
        await stage.happen(card("first", "Claude asks"))
        await stage.happen(card("second", "Codex asks"))
        voice.holdsPlaying = false
        stage.clock.advance(by: .milliseconds(Int(seconds * 1000)))
        await stage.goOn()
        #expect(voice.said.count == 1 + count)
    }

    @Test func whatHasBecomeOldWhileItWasMadeIsNotSaid() async {
        voice.holdsMaking = true
        await stage.happen(card("c", "Claude asks"))
        stage.clock.advance(by: .seconds(5))
        await stage.goOn()
        #expect(voice.made.count == 1 && voice.begun == [] && stage.announcer.isResting)
    }

    /// Said at 0.8 s. What comes 4 s before the pause is over is 4 s old then, and what comes earlier is too old.
    @Test(arguments: [(5.0, 0, 10.0), (5.1, 1, 4.9), (10.0, 1, 0.8)]) func betweenTwoThereIsAPause(seconds: Double, count: Int, later: Double) async {
        await stage.happen(telling("A"))
        await stage.pass(0.8)
        await stage.pass(seconds)
        await stage.happen(telling("B"))
        #expect((stage.clock.sleeping == 1) == (count == 1), "nobody waits for what will be too old")
        await stage.pass(later - 0.01)
        #expect(voice.said.count == 1)
        await stage.pass(0.01)
        #expect(voice.said.count == 1 + count)
    }

    @Test func whoWaitsForTheUserIsNotHeldBackByThePause() async {
        await stage.happen(telling("A"))
        await stage.pass(0.8)
        await stage.happen(telling("B", nil, .done))
        await stage.pass(2)
        await stage.happen(telling("C", nil, .needed))
        await stage.pass(0.8)
        #expect(voice.said == ["A, in shop.", "C, in shop. B, in shop."], "and what has waited is said with it")
    }

    // MARK: Several

    @Test func severalAtOnceAreOneSentenceWithTheMostImportantFirst() async {
        await stage.happen(
            telling("news", nil, .done), telling("one", nil, .needed, crowd: .agents, weight: 3), telling("fail", nil, .failed, weight: 2), telling("two", nil, .needed, crowd: .agents, weight: 3), telling("warn", nil, .done, weight: 1)
        )
        await stage.pass(0.8)
        #expect(voice.said == ["one, in shop. And four more things."])
    }

    @Test func aCardTakesWhatIsBeingMadeAlong() async {
        voice.holdsMaking = true
        await stage.happen(telling("A"))
        await stage.pass(0.8)
        voice.holdsMaking = false
        await stage.happen(card("c", "Claude asks"))
        #expect(voice.made == ["A, in shop.", "Claude asks, in shop. A, in shop."] && voice.said == [voice.made[1]] && !voice.hasClashed)
    }

    /// Calling one off takes a moment, and the hub tells of other things in it.
    @Test(arguments: [true, false]) func whatIsCalledOffIsTakenAlongOnceAndNotAfterAHush(isHushed: Bool) async {
        voice.holdsMaking = true
        let done = telling("A"), asks = card("c", "Claude asks")
        await stage.happen(done)
        await stage.pass(0.8)
        voice.holdsMaking = false
        if isHushed { stage.announcer.hush() }
        for _ in 0..<3 { stage.announcer.hear([], of: [asks, done], isSeen: false) }
        await stage.settle()
        #expect(voice.said == [isHushed ? "Claude asks, in shop." : "Claude asks, in shop. A, in shop."] && voice.made.count == 2)
    }

    /// It was over, and is so again before the first sentence of it has ended.
    @Test func whatComesAgainWhileItIsCalledOffIsSaidOnce() async {
        voice.holdsMaking = true
        let done = telling("A")
        await stage.happen(done)
        await stage.pass(0.8)
        voice.holdsMaking = false
        stage.announcer.hear([], of: [], isSeen: false)
        stage.announcer.hear([done], of: [done], isSeen: false)
        stage.announcer.hear([], of: [card("c", "Claude asks"), done], isSeen: false)
        await stage.settle()
        await stage.pass(0.8)
        #expect(voice.said == ["Claude asks, in shop."], "the other one waits for the pause")
        await stage.pass(5)
        #expect(voice.made.count == 2 && stage.announcer.isResting)
    }

    @Test func twoCardsAreSaidOneAfterTheOther() async {
        voice.holdsMaking = true
        await stage.happen(card("c", "Claude asks", of: "s"))
        voice.holdsMaking = false
        await stage.happen(card("d", "Claude wants more", of: "s"))
        #expect(voice.made.count == 1)
        await stage.goOn()
        #expect(voice.said == ["Claude asks, in shop.", "Claude wants more, in shop."] && !voice.hasClashed)
    }

    @Test func whenOneOfSeveralIsOverTheRestIsSaid() async {
        voice.holdsMaking = true
        await stage.happen(telling("A"), telling("B"))
        await stage.pass(0.8)
        await stage.end("A")
        voice.holdsMaking = false
        await stage.goOn()
        #expect(voice.made == ["A, in shop. B, in shop.", "B, in shop."] && voice.said == ["B, in shop."])
    }

    @Test func oneThatHasNothingToSayAnyMoreIsLeftOut() async {
        await stage.happen(.happening("A", Spoken(.done) { nil }, weight: 1))
        await stage.pass(0.8)
        #expect(voice.made == [])
        await stage.happen(.happening("B", Spoken(.done) { nil }, weight: 1), telling("C"))
        await stage.pass(0.8)
        #expect(voice.said == ["C, in shop."])
    }

    // MARK: One thing once

    @Test(arguments: [true, false]) func aCardAndItsSessionAreOneThing(isCardFirst: Bool) async {
        let waits = telling("waits", "Claude needs you", .needed, of: "s"), asks = card("c", "Claude asks", of: "s")
        await stage.happen(isCardFirst ? asks : waits)
        await stage.pass(0.3)
        await stage.happen(isCardFirst ? waits : asks)
        await stage.pass(5)
        #expect(voice.said == ["Claude asks, in shop."])
    }

    @Test func aCardTakesThePlaceOfItsSessionThatIsBeingMade() async {
        voice.holdsMaking = true
        await stage.happen(telling("waits", "Claude needs you", .needed, of: "s"))
        await stage.pass(0.8)
        voice.holdsMaking = false
        await stage.happen(card("c", "Claude asks", of: "s"))
        #expect(voice.said == ["Claude asks, in shop."])
    }

    @Test(arguments: [(4.9, 1), (5.0, 2)]) func aCardThatWasSaidJustNowCounts(seconds: Double, count: Int) async {
        await stage.happen(card("c", "Claude asks", of: "s"))
        await stage.end("c")
        await stage.pass(seconds)
        await stage.happen(telling("waits", "Claude needs you", .needed, of: "s"))
        await stage.pass(0.8)
        #expect(voice.said.count == count)
    }

    /// The user sees the card after a click and answers it, and the list of sessions is a moment behind. So it is with one that has stood for long.
    @Test(arguments: [(4.9, true, 0), (5.0, true, 1), (4.9, false, 1), (5.0, false, 2)]) func aCardThatIsOverJustNowCountsAlsoWhenItWasNotSaid(seconds: Double, isSeen: Bool, count: Int) async {
        if isSeen { stage.announcer.clicked() }
        await stage.happen(card("c", "Claude asks", of: "s"))
        await stage.pass(20)
        await stage.end("c")
        await stage.pass(seconds)
        await stage.happen(telling("waits", "Claude needs you", .needed, of: "s"))
        await stage.pass(0.8)
        #expect(voice.said.count == count)
    }

    @Test func anotherSessionAndAnotherKindOfThingAreNotMeant() async {
        await stage.happen(card("c", "Claude asks", of: "s"), telling("waits", "Codex needs you", .needed, of: "t"), telling("done", "Claude is done", .done, of: "s"))
        await stage.pass(0.8)
        #expect(voice.said == ["Claude asks, in shop.", "Codex needs you, in shop. Claude is done, in shop."])
    }

    @Test func aDetailThatComesAfterwardsIsNotSaidAndTheNextRequestIs() async {
        await stage.happen(telling("waits", "Claude needs you", .needed, of: "s"))
        await stage.pass(0.8)
        await stage.pass(60)
        await stage.happen(card("c", "Claude asks", of: "s"))
        #expect(voice.said == ["Claude needs you, in shop."])
        await stage.end("c")
        await stage.happen(card("d", "Claude wants more", of: "s"))
        #expect(voice.said.last == "Claude wants more, in shop.", "two requests are two things")
    }

    @Test(arguments: [true, false]) func aNewWaitIsNotTheOneBefore(wasOver: Bool) async {
        let waits = telling("waits", "Claude needs you", .needed, of: "s")
        await stage.happen(waits)
        await stage.pass(0.8)
        if wasOver { await stage.end("waits") } else { await stage.happen(waits) }
        await stage.happen(card("c", "Claude asks", of: "s"))
        #expect(voice.said.count == 2)
    }

    // MARK: Quiet

    @Test(arguments: Quiet.Reason.allCases) func whatIsMissedInTheQuietIsNotSaidLater(reason: Quiet.Reason) async {
        stage.room.reasons = [reason]
        await stage.happen(card("c", "Claude asks"))
        #expect(voice.made == [] && stage.room.asked == 1)
        stage.room.reasons = []
        await stage.happen(telling("A"))
        await stage.pass(0.8)
        #expect(voice.said == ["A, in shop."])
    }

    @Test func aQuietThatBeginsWhileItIsMadeCounts() async {
        stage.room.onAsked = { [stage] in if $0 == 2 { stage.room.reasons = [.call] } }
        await stage.happen(card("c", "Claude asks"))
        #expect(voice.made.count == 1 && voice.begun == [] && stage.announcer.isResting)
    }

    @Test(arguments: [true, false]) func hushEndsWhatIsMadeOrSaidAndWhatWaits(isMade: Bool) async {
        if isMade { voice.holdsMaking = true } else { voice.holdsPlaying = true }
        await stage.happen(card("c", "Claude asks"))
        await stage.happen(telling("A"))
        #expect(voice.isHeld)
        await stage.hush()
        await stage.pass(20)
        #expect(voice.said == [] && voice.made.count == 1 && stage.announcer.isResting && !voice.isHeld)
    }

    @Test func hushWhileItWaitsOrIsAskedForQuiet() async {
        await stage.happen(telling("A"))
        await stage.hush()
        #expect(stage.announcer.isResting && stage.clock.sleeping == 0, "no timer is left")
        for moment in [1, 2] {
            let stage = Stage()
            stage.room.onAsked = { [weak stage] in if $0 == moment { stage?.announcer.hush() } }
            await stage.happen(card("c", "Claude asks"))
            #expect(stage.voice.made.count == moment - 1 && stage.voice.begun == [])
        }
    }

    @Test func whatIsSeenInTheOpenHubIsNotSaidAfterwards() async {
        await stage.happen(card("c", "Claude asks"), telling("A"), isSeen: true)
        await stage.happen(card("c", "Claude asks"))
        await stage.pass(5)
        #expect(voice.made == [] && stage.room.asked == 0)
    }

    // MARK: Choices

    @Test func aTopicThatIsOffIsNotSaidNorFoundOutAbout() async {
        var gathered = 0
        await stage.happen(telling("A", nil, Spoken.Topic(rawValue: "news"), gather: { gathered += 1 }))
        #expect(gathered == 0 && stage.announcer.isResting && stage.clock.sleeping == 0)
    }

    @Test func aTopicThatIsTurnedOffMeanwhileIsNotSaid() async {
        voice.holdsMaking = true
        await stage.happen(telling("A"))
        await stage.pass(0.8)
        stage.choices.topics = [.needed]
        await stage.goOn()
        #expect(voice.made.count == 1 && voice.begun == [])
    }

    @Test func namesAreLeftOutAlsoOfWhatIsBeingMade() async {
        voice.holdsMaking = true
        await stage.happen(card("c", "Claude asks"))
        stage.choices.saysNames = false
        voice.holdsMaking = false
        await stage.goOn()
        #expect(voice.made == ["Claude asks, in shop.", "Claude asks."] && voice.said == ["Claude asks."])
    }

    // MARK: Failures

    @Test(arguments: [SpeechFailure.output, .breakdown]) func aFailureIsOfOneSentence(failure: SpeechFailure) async {
        voice.failsToPlay = failure
        await stage.happen(card("c", "Claude asks"))
        #expect(stage.announcer.trouble == failure && voice.made.count == 1, "it is not tried again")
        voice.failsToPlay = nil
        await stage.happen(card("d", "Claude asks"))
        #expect(stage.announcer.trouble == nil && voice.said.count == 1)
    }

    @Test(arguments: [SpeechFailure.unusable, .model(.missing), .model(.damaged)]) func afterSomeNothingIsTriedUntilAskedTo(failure: SpeechFailure) async {
        voice.failsToMake = failure
        voice.holdsMaking = true
        await stage.happen(card("c", "Claude asks"))
        await stage.happen(card("d", "Codex asks"))
        await stage.goOn()
        #expect(stage.announcer.trouble == failure && voice.made.count == 1, "what waited is let go")
        (voice.failsToMake, voice.holdsMaking) = (nil, false)
        await stage.happen(card("e", "Claude asks"))
        #expect(voice.made.count == 1 && stage.room.asked == 1)
        await stage.announcer.tryAgain()
        #expect(stage.announcer.trouble == nil && voice.resets == 1)
        await stage.happen(card("f", "Claude asks"))
        #expect(voice.said.count == 1)
    }

    @Test(arguments: [SpeechFailure.cancelled, .busy, .text, .gone]) func whatIsOfNoOnesConcernIsNotTold(failure: SpeechFailure) async {
        voice.failsToMake = failure
        await stage.happen(card("c", "Claude asks"))
        #expect(stage.announcer.trouble == nil && stage.announcer.isResting)
    }

    // MARK: The example, and the end

    @Test(arguments: Quiet.Reason.allCases) func anExampleIsSaidInTheQuietButNotIntoACall(reason: Quiet.Reason) async {
        stage.room.reasons = [reason]
        stage.announcer.sayExample()
        #expect(stage.announcer.isSayingExample)
        await stage.settle()
        #expect(voice.said == (reason == .call ? [] : [Utterance.example]) && voice.made == voice.said && !stage.announcer.isSayingExample)
    }

    @Test func askedForTwiceAnExampleIsNotBrokenOff() async {
        voice.holdsPlaying = true
        stage.announcer.sayExample()
        await stage.settle()
        stage.announcer.sayExample()
        #expect(voice.isHeld)
        await stage.goOn()
        #expect(voice.said == [Utterance.example])
    }

    @Test func aCallThatBeginsBeforeTheExampleIsReady() async {
        stage.room.onAsked = { [stage] in if $0 == 2 { stage.room.reasons = [.call] } }
        stage.announcer.sayExample()
        await stage.settle()
        #expect(voice.made.count == 1 && voice.begun == [])
    }

    @Test func anExampleTakesThePlaceOfWhatIsSaidAndIsSaidOnce() async {
        voice.holdsPlaying = true
        await stage.happen(card("c", "Claude asks"))
        voice.holdsPlaying = false
        stage.announcer.sayExample()
        stage.announcer.sayExample()
        await stage.settle()
        #expect(voice.said == [Utterance.example] && !voice.hasClashed)
        voice.failsToMake = .unusable
        stage.announcer.sayExample()
        await stage.settle()
        #expect(stage.announcer.trouble == .unusable)
    }

    @Test(arguments: [true, false]) func atTheEndNothingIsLeft(isExample: Bool) async {
        voice.holdsPlaying = true
        if isExample { stage.announcer.sayExample() } else { await stage.happen(card("c", "Claude asks")) }
        await stage.settle()
        await stage.announcer.end()
        await stage.settle()
        #expect(voice.resets == 1 && voice.said == [] && stage.announcer.isResting && stage.clock.sleeping == 0 && !stage.announcer.isSayingExample)
    }

    /// Everything is what it was, but for the time.
    @Test func manyCardsAreRememberedAndNotAllOfThem() async {
        stage.choices.topics = []
        for number in 0..<80 { await stage.happen(card("\(number)", "Claude asks")); await stage.end("\(number)") }
        stage.choices.topics = [.needed]
        await stage.happen(card("79", "Claude asks"))
        #expect(voice.said == [])
        await stage.happen(card("0", "Claude asks"))
        #expect(voice.said.count == 1)
    }
}
