import Announcing
import AppKit
import Foundation
@testable import NotchHub
@testable import NotchShell
@testable import SettingsWindow
import Speech
import SpokenWords
import SwiftUI
import Testing
import TestSupport
import VoiceModel

/// What is chosen for the voice, and how it is turned on and off.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct VoiceDeskTests {
    private final class Hub: HubToHear {
        var audience: [any HubAudience] = []
        var isLookedAt = false
        func join(_ listener: any HubAudience) { audience.append(listener) }
        func leave(_ listener: any HubAudience) { audience.removeAll { $0 === listener } }
    }

    @MainActor
    private final class Bench {
        let scratch: ScratchSettings, choices: VoiceChoices
        let voice = FakeVoice(), mac = FakeMac(), hub = Hub(), clock = TestClock(), keeper: FakeKeeper
        private(set) lazy var desk = VoiceDesk(choices, voice, keeper, VoiceRoom(choices, mac), time: .init(clock))

        init(_ model: ModelState = .ready, isOn: Bool = true, fetched: ModelState = .ready) throws {
            scratch = try ScratchSettings()
            choices = VoiceChoices(scratch.defaults)
            choices.isOn = isOn
            keeper = FakeKeeper(model, fetched: fetched)
            desk.start(hub)
        }

        func isReady() async -> Bool { await eventually { desk.isSpeaking && voice.resets == 1 } }

        /// A card of some module.
        func card() {
            let card = Attention(id: UUID(), title: "T", announcement: "A", spoken: Spoken(.needed) { SpokenPhrase("Claude needs you", "in shop") })
            hub.audience.forEach { $0.hear(HubNews(new: [], signal: HubSignal(title: "Hub", attention: card), isSeen: hub.isLookedAt)) }
        }
    }

    // MARK: Choices

    @Test func beginsWithTheUsual() throws {
        let scratch = try ScratchSettings(), choices = VoiceChoices(scratch.defaults)
        #expect(!choices.isOn && !choices.isMuted && choices.saysNames && choices.isUntouched)
        #expect(VoiceTopic.all.filter { !choices.has($0) }.map(\.id) == ["news"])
        #expect(choices.announced == Announcer.Choices(topics: [.needed, .failed, .done, .load, .limits], saysNames: true))
    }

    @Test func remembersWhatWasChosen() throws {
        let scratch = try ScratchSettings(), first = Preferences(scratch.defaults).voice
        (first.isOn, first.isMuted, first.saysNames) = (true, true, false)
        first.set(VoiceTopic.all[0], false)
        first.set(VoiceTopic.all[5], true)
        let second = Preferences(scratch.defaults).voice
        #expect(second.isOn && second.isMuted && !second.saysNames && !second.isUntouched && second.announced.topics == [])
        second.isMuted = false
        #expect(second.announced == Announcer.Choices(topics: [.failed, .done, .load, .limits, .news], saysNames: false))
    }

    @Test func whatMakesNoSenseIsTheUsual() throws {
        for junk in ["sideways", ["a": "b"], 7.5] as [Any] {
            let scratch = try ScratchSettings()
            for key in ["speaks", "voiceMuted", "voiceSaysNames", "voiceTopics"] { scratch.defaults.set(junk, forKey: key) }
            let choices = VoiceChoices(scratch.defaults)
            #expect(!choices.isOn && !choices.isMuted && choices.saysNames && choices.announced.topics.count == 5)
        }
    }

    // MARK: On and off

    @Test func offItAsksNobody() async throws {
        let bench = try Bench(isOn: false)
        #expect(bench.hub.audience.isEmpty && bench.mac.onBegin == nil && bench.voice.resets == 0)
        #expect(await !bench.keeper.isWatched)
        #expect(bench.desk.model == nil && bench.desk.commands.allSatisfy { !$0.isThere() })
    }

    @Test func itSpeaksOnceItHasAllItNeeds() async throws {
        let bench = try Bench(.absent(canFetch: true), isOn: false)
        bench.desk.turn(on: true)
        #expect(await eventually { bench.desk.model == .absent(canFetch: true) } && bench.hub.audience.isEmpty && !bench.desk.isSpeaking)
        #expect(await bench.keeper.fetches == 0, "nothing is fetched before the user says so")
        bench.desk.fetch()
        #expect(await eventually { bench.desk.model == .fetching(percent: 0) })
        await bench.keeper.set(.ready)
        #expect(await bench.isReady() && bench.hub.audience.count == 1 && bench.mac.onBegin != nil)
        bench.card()
        #expect(await eventually { bench.voice.said == ["Claude needs you, in shop."] })
    }

    @Test(arguments: [true, false]) func turnedOffNothingGoesOn(isFetching: Bool) async throws {
        let bench = try Bench(isFetching ? .fetching(percent: 7) : .ready)
        #expect(await eventually { bench.desk.model != nil })
        if !isFetching {
            #expect(await bench.isReady())
            bench.voice.holdsPlaying = true
            bench.card()
            #expect(await eventually { bench.voice.isHeld })
        }
        bench.desk.turn(on: false)
        #expect(bench.hub.audience.isEmpty && bench.mac.onBegin == nil && !bench.choices.isOn)
        #expect(await eventually { bench.desk.isResting && bench.voice.resets == (isFetching ? 0 : 2) } && bench.voice.said == [])
        #expect(await eventually { await bench.keeper.cancellations == (isFetching ? 1 : 0) })
    }

    /// In mid-word, and before any of it has come to an end.
    @Test func turnedOffAndOnAgainQuicklyItSpeaksOnceOfWhatComesThen() async throws {
        let bench = try Bench()
        #expect(await bench.isReady())
        bench.voice.holdsPlaying = true
        bench.card()
        #expect(await eventually { bench.voice.isHeld })
        bench.voice.holdsPlaying = false
        for _ in 0..<20 { bench.desk.turn(on: false); bench.desk.turn(on: true) }
        #expect(await eventually { bench.desk.isResting && bench.voice.resets == 41 } && bench.voice.said == [] && bench.desk.isSpeaking)
        bench.card()
        #expect(await eventually { bench.voice.said.count == 1 && bench.desk.isResting } && !bench.voice.hasClashed && bench.hub.audience.count == 1)
    }

    @Test func aFetchCanBeCancelled() async throws {
        let bench = try Bench(.fetching(percent: 7))
        #expect(await eventually { bench.desk.model == .fetching(percent: 7) })
        bench.desk.cancelFetch()
        #expect(await eventually { bench.desk.model == .absent(canFetch: true) } && bench.choices.isOn)
    }

    @Test func removedItIsOffAndGone() async throws {
        let bench = try Bench()
        #expect(await bench.isReady())
        bench.desk.remove()
        #expect(!bench.choices.isOn && !bench.desk.isSpeaking)
        #expect(await eventually { bench.desk.model == .absent(canFetch: true) })
        #expect(await bench.keeper.removals == 1)
    }

    @Test(arguments: [ModelState.broken(.damaged), .ready]) func aModelThatCannotBeUsedIsLookedAt(found: ModelState) async throws {
        let bench = try Bench(fetched: found)
        #expect(await bench.isReady())
        bench.voice.failsToMake = .model(.damaged)
        bench.card()
        #expect(await eventually { await bench.keeper.checks == 1 })
        #expect(await eventually { bench.desk.model == found } && bench.desk.isSpeaking == (found == .ready))
        #expect(bench.desk.trouble == .model(.damaged))
        bench.voice.failsToMake = nil
        if found == .ready { bench.desk.tryAgain() } else { await bench.keeper.set(.ready) } // after another download
        #expect(await eventually { bench.desk.isSpeaking && bench.desk.trouble == nil && bench.desk.isResting })
        bench.card()
        #expect(await eventually { bench.voice.said.count == 1 })
    }

    @Test func aVoiceThatHasStoppedIsStartedAnewOnlyByTheUser() async throws {
        let bench = try Bench()
        #expect(await bench.isReady())
        bench.voice.failsToMake = .unusable
        bench.card()
        #expect(await eventually { bench.desk.trouble == .unusable })
        bench.card()
        #expect(bench.voice.made.count == 1)
        #expect(await bench.keeper.checks == 0)
        bench.voice.failsToMake = nil
        bench.desk.tryAgain()
        #expect(await eventually { bench.desk.trouble == nil && bench.voice.resets == 2 })
    }

    @Test func theReasonForTheSilenceIsThatOfTheLastLook() async throws {
        let bench = try Bench()
        #expect(await bench.isReady())
        #expect(await eventually { bench.mac.asked == 1 })
        bench.mac.reasons = [.call, .noSound]
        await bench.desk.look()
        #expect(bench.desk.silence == .call)
        bench.hub.isLookedAt = true
        await bench.desk.look()
        #expect(bench.desk.silence == .looking && bench.mac.asked == 2, "the Mac is not asked where the hub knows already")
        bench.desk.mute(true)
        #expect(await eventually { bench.desk.silence == .muted } && bench.mac.asked == 2)
        bench.desk.turn(on: false)
        await bench.desk.look()
        #expect(bench.desk.silence == nil)
    }

    @Test func anExampleIsSaidAlsoWhenMuted() async throws {
        let bench = try Bench()
        #expect(await bench.isReady())
        bench.desk.mute(true)
        bench.desk.sayExample()
        #expect(await eventually { bench.voice.said.count == 1 && !bench.desk.isSayingExample })
        bench.mac.reasons = [.call]
        bench.desk.mute(false)
        bench.desk.sayExample()
        #expect(await eventually { bench.desk.silence == .call && !bench.desk.isSayingExample } && bench.voice.said.count == 1)
    }

    /// In a copy that was built without the voice there is nothing to be turned on.
    @Test func withoutItsPartsThereIsNoVoice() throws {
        let scratch = try ScratchSettings(), folder = try ScratchFolder(), app = folder.file("Hub.app")
        try FileManager.default.createDirectory(at: app.appending(path: "Contents/Helpers"), withIntermediateDirectories: true)
        try Data("<plist><dict/></plist>".utf8).write(to: app.appending(path: "Contents/Info.plist"))
        let choices = VoiceChoices(scratch.defaults), bundle = try #require(Bundle(url: app)), program = app.appending(path: "Contents/Helpers/notch-voice")
        #expect(VoiceDesk(choices, in: bundle) == nil)
        try Data().write(to: program)
        #expect(VoiceDesk(choices, in: bundle) == nil)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: program.path)
        #expect(VoiceDesk(choices, in: bundle) != nil)
    }

    // MARK: The settings

    @Test func eachStateHasItsWords() {
        func face(_ model: ModelState?, _ trouble: SpeechFailure? = nil, _ silence: Quiet.Reason? = nil) -> VoiceFace? { VoiceFace(model, trouble, silence) }
        #expect(face(nil) == nil)
        let models: [(ModelState, VoiceFace.Action?, ConnectionLight)] = [
            (.absent(canFetch: true), .fetch, .attention), (.absent(canFetch: false), nil, .broken), (.fetching(percent: 42), nil, .underWay), (.broken(.unreachable), .tryAgain, .broken), (.broken(.disk), .tryAgain, .broken), (.broken(.damaged), .fetchAgain, .broken),
        ]
        for (model, action, light) in models { #expect(face(model, .unusable, .call)?.action == action && face(model)?.light == light, "\(model)") }
        #expect(face(.fetching(percent: 42))?.words == "Downloading the voice, 42%")
        #expect(face(.ready)?.words == "Ready to speak." && face(.ready)?.light == .good && face(.ready, .cancelled)?.light == .good)
        #expect(face(.ready, .unusable, .call)?.action == .tryAgain && face(.ready, .model(.damaged))?.action == .tryAgain && face(.ready, .output)?.light == .attention && face(.ready, .breakdown)?.light == .attention)
        let silences = Quiet.Reason.allCases.compactMap { face(.ready, nil, $0) }
        #expect(Set(silences.map(\.words)).count == Quiet.Reason.allCases.count && silences.allSatisfy { $0.light == .off } && silences.filter { $0.action == .unmute }.count == 1)
    }

    /// Each button of the line does what it says.
    @Test func theLineHelpsItself() async throws {
        func press(_ title: String, _ bench: Bench) async throws {
            let settings = SettingsWindow([.voice(bench.desk)], onLook: {}, leave: {})
            settings.prepare()
            let window = try #require(settings.window)
            #expect(await eventually { AccessibleTree(window).button(title) != nil }, "\(title)")
            _ = AccessibleTree(window).button(title)?.perform(#selector(NSAccessibilityElement.accessibilityPerformPress))
        }
        for (model, title) in [(ModelState.absent(canFetch: true), "Download"), (.broken(.unreachable), "Try Again"), (.broken(.damaged), "Download Again")] {
            let bench = try Bench(model)
            try await press(title, bench)
            #expect(await eventually { await bench.keeper.fetches == 1 }, "\(title)")
        }
        let fetching = try Bench(.fetching(percent: 3))
        try await press("Cancel", fetching)
        #expect(await eventually { await fetching.keeper.cancellations == 1 })
        let muted = try Bench()
        #expect(await muted.isReady())
        muted.desk.mute(true)
        try await press("Unmute", muted)
        #expect(await eventually { !muted.choices.isMuted })
        try await press("Play Example", muted)
        #expect(await eventually { muted.voice.said.count == 1 })
        muted.voice.failsToMake = .unusable
        muted.card()
        try await press("Try Again", muted)
        #expect(await eventually { muted.desk.trouble == nil && muted.voice.resets == 2 })
        #expect(await muted.keeper.fetches == 0)
    }

    enum Kind: String, CaseIterable { case off, offAndThere, missing, fetching, unreachable, on, call, muted, failed }

    /// Pictures to look at, where asked for: `NOTCH_PICTURES=<folder>`.
    @Test(arguments: Kind.allCases, [NSAppearance.Name.aqua, .darkAqua])
    func thePaneFitsItsWindow(kind: Kind, look: NSAppearance.Name) async throws {
        let model: ModelState = switch kind {
        case .off, .missing: .absent(canFetch: true)
        case .fetching: .fetching(percent: 42)
        case .unreachable: .broken(.unreachable)
        case .offAndThere, .on, .call, .muted, .failed: .ready
        }
        let bench = try Bench(model, isOn: kind != .off && kind != .offAndThere)
        if kind == .call { bench.mac.reasons = [.call] }
        if kind == .failed {
            #expect(await bench.isReady())
            bench.voice.failsToMake = .unusable
            bench.card()
            #expect(await eventually { bench.desk.trouble == .unusable })
        }
        if kind == .muted { bench.desk.mute(true) }
        let settings = SettingsWindow([.voice(bench.desk)], onLook: {}, leave: {})
        settings.prepare()
        let window = try #require(settings.window), view = try #require(window.contentView?.superview)
        window.appearance = NSAppearance(named: look)
        #expect(await eventually { bench.desk.model == model })
        try await Task.sleep(for: .milliseconds(400))
        let words = AccessibleTree(window).words
        #expect(window.title == "Voice" && window.contentLayoutRect.height > 80 && window.contentLayoutRect.height < 720)
        func says(_ text: String) -> Bool { words.contains { $0.contains(text) } }
        #expect(says("Say Aloud What Happens") && says("Others in the room"))
        #expect(says("Say Names of Projects") == [.on, .call, .muted, .failed].contains(kind) && says("Play Example") == [.on, .call, .muted].contains(kind))
        #expect(says("Remove the Voice") == (model == .ready) && says("Cancel") == (kind == .fetching) && says("Download") == [.missing, .fetching].contains(kind))
        guard let folder = ProcessInfo.processInfo.environment["NOTCH_PICTURES"] else { return }
        let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: picture)
        try picture.representation(using: .png, properties: [:])?.write(to: URL(filePath: folder).appending(path: "voice-\(kind)-\(look == .aqua ? "light" : "dark").png"))
    }
}
