import AgentsFeature
import Announcing
import Core
import Foundation
import HubKit
@testable import NotchHub
@testable import NotchShell
import Speech
import SpokenWords
import SwiftUI
import Testing
import TestSupport

/// The whole way, from a request and a list of sessions to what is said, with the real hub on a display that is not there and a voice without a sound.
@MainActor @Suite(.timeLimit(.minutes(1)))
struct VoiceHubTests {
    @MainActor
    private final class House {
        let scratch: ScratchSettings
        let preferences: Preferences
        let voice = FakeVoice(), mac = FakeMac(), keeper: FakeKeeper, clock = TestClock(), broker = RequestBroker()
        let sessions: AgentsStore, hub: ModuleHub, shell: NotchShell<Text>, desk: VoiceDesk
        private let tasks: [Task<Void, Never>]

        init(_ scratch: ScratchSettings? = nil, isOn: Bool = true) throws {
            let scratch = try scratch ?? ScratchSettings(), preferences = Preferences(scratch.defaults)
            (self.scratch, self.preferences) = (scratch, preferences)
            preferences.voice.isOn = isOn
            keeper = FakeKeeper(.ready)
            let changes = ModuleChanges()
            sessions = AgentsStore { changes.tell() }
            let requests = RequestStore(broker: broker) { changes.tell() }
            tasks = [Task { await requests.follow() }]
            let hub = ModuleHub([.agents(sessions: sessions, requests: requests, changes: changes, isAnsweringOff: false, open: { _ in true }, run: {})])
            self.hub = hub
            let screen = Screen(id: 1, frame: CGRect(x: -20000, y: -20000, width: 1512, height: 982), camera: .notch(CGRect(x: -19336.5, y: -19050, width: 185, height: 32)))
            shell = NotchShell(
                signal: hub.signal, novelty: preferences.novelty, surroundings: Surroundings(screens: { [screen] }, pointer: { CGPoint(x: -19244, y: -19028) }, announce: { _ in }),
                onOpen: { hub.opened() }, onClose: { hub.seen() }
            ) { _, _ in Text("page") }
            shell.arrange()
            desk = VoiceDesk(preferences.voice, voice, keeper, VoiceRoom(preferences.voice, mac), time: .init(clock))
            desk.start(shell)
            hub.start { [shell] in shell.show($0) }
        }

        func end() {
            tasks.forEach { $0.cancel() }
            shell.surfaces.values.forEach { $0.remove() }
        }

        func isReady() async -> Bool { await eventually { desk.isSpeaking && desk.trouble == nil && voice.resets == 1 } }

        func ask(_ command: String = "git push", session: String = "s", reply: FakeReply = FakeReply()) async -> RequestID {
            let id = RequestID(), request = PermissionRequest(source: .test, sessionID: session, folder: "~/work/shop", tool: "Bash", parts: [.init(label: "command", text: command)])
            await broker.admit(IncomingRequest(id: id, request: request, reply: reply))
            return id
        }

        func tell(_ all: (String, Session.Activity)..., since: Double = 1) async {
            await sessions.follow(ListSource(lists: [all.map { name, activity in
                Session(id: .init(source: .test, value: name), name: name, folder: URL(filePath: "/work/shop"), activity: activity, since: Date(timeIntervalSince1970: since), processID: 1)
            }]))
        }

        /// Until the time has to go on.
        func waits() async -> Bool { await eventually { clock.sleeping > 0 } }
        func pass(_ seconds: Double) { clock.advance(by: .milliseconds(Int(seconds * 1000))) }
    }

    /// The card has opened the hub before anybody asks what is new.
    @Test(arguments: [true, false]) func aRequestIsSaidThoughItsCardOpens(lightsUp: Bool) async throws {
        let house = try House()
        defer { house.end() }
        house.shell.lightsUp = lightsUp
        #expect(await house.isReady())
        _ = await house.ask()
        #expect(await eventually { house.voice.said == ["Claude is asking to run git push, in shop."] })
        #expect(house.shell.surfaces[1]?.model.mode == NotchMode(overview: .closed, isAttending: true))
        await house.tell(("s", .waiting))
        #expect(await eventually { house.hub.signal.happenings.count == 1 })
        house.pass(1)
        #expect(await eventually { house.desk.isResting } && house.voice.said.count == 1, "the session and its card are one thing")
    }

    @Test func aSessionThatWaitsIsSaidAndAnswersAreNot() async throws {
        let house = try House()
        defer { house.end() }
        #expect(await house.isReady())
        await house.tell(("s", .waiting))
        #expect(await house.waits())
        await house.tell(("s", .working), since: 2)
        house.pass(1)
        #expect(await eventually { house.desk.isResting } && house.voice.made == [])
        await house.tell(("s", .waiting), since: 3)
        #expect(await house.waits())
        house.pass(0.8)
        #expect(await eventually { house.voice.said == ["Claude needs you, in shop."] })
    }

    @Test func openingTheHubEndsWhatIsSaidAlsoWhenItClosesAtOnce() async throws {
        let house = try House()
        defer { house.end() }
        #expect(await house.isReady())
        house.voice.holdsPlaying = true
        await house.tell(("s", .waiting))
        #expect(await house.waits())
        house.pass(0.8)
        #expect(await eventually { house.voice.isHeld })
        house.shell.surfaces[1]?.handle(.pointerRested)
        house.shell.surfaces[1]?.handle(.pointerLeft)
        #expect(await eventually { house.desk.isResting } && house.voice.said == [] && !house.voice.isHeld)
    }

    @Test func whatComesWhileTheHubIsOpenIsNotSaid() async throws {
        let house = try House()
        defer { house.end() }
        #expect(await house.isReady())
        house.shell.surfaces[1]?.handle(.clicked)
        await house.tell(("s", .waiting))
        #expect(await eventually { house.hub.signal.happenings.count == 1 })
        house.shell.surfaces[1]?.handle(.dismissed)
        #expect(house.desk.isResting && house.voice.made == [] && house.clock.sleeping == 0)
    }

    @Test(arguments: [true, false]) func aLockedScreenEndsItAtOnce(isMade: Bool) async throws {
        let house = try House()
        defer { house.end() }
        #expect(await house.isReady())
        if isMade { house.voice.holdsMaking = true } else { house.voice.holdsPlaying = true }
        _ = await house.ask()
        #expect(await eventually { house.voice.isHeld })
        house.mac.onBegin?()
        #expect(await eventually { house.desk.isResting } && house.voice.said == [] && house.voice.begun.count == (isMade ? 0 : 1))
    }

    @Test func aNewStartSaysNothingAgain() async throws {
        let first = try House()
        #expect(await first.isReady())
        await first.tell(("s", .waiting))
        #expect(await first.waits())
        first.pass(0.8)
        #expect(await eventually { first.voice.said.count == 1 })
        first.end()
        let second = try House(first.scratch)
        defer { second.end() }
        #expect(await second.isReady())
        await second.tell(("s", .waiting))
        #expect(await eventually { second.hub.signal.happenings.count == 1 } && second.desk.isResting && second.clock.sleeping == 0)
        await second.tell(("s", .waiting), ("t", .waiting))
        #expect(await second.waits())
        second.pass(0.8)
        #expect(await eventually { second.voice.said.count == 1 })
    }

    /// What is there when the voice is turned on is nothing new, not even a card.
    @Test func turnedOnItSaysNothingOfWhatStands() async throws {
        let house = try House(isOn: false)
        defer { house.end() }
        let id = await house.ask()
        #expect(await eventually { house.hub.signal.attention?.id == id.value } && house.shell.audience.isEmpty)
        #expect(await !house.keeper.isWatched && house.mac.asked == 0 && house.mac.onBegin == nil && house.voice.resets == 0, "while it is off nobody is asked")
        house.desk.turn(on: true)
        #expect(await house.isReady())
        await house.tell(("t", .finishedOnce))
        _ = await house.ask("git commit", session: "u")
        #expect(await eventually { house.hub.signal.attention?.detail == "1 of 2" } && house.voice.made == [])
        house.desk.turn(on: false)
        #expect(house.shell.audience.isEmpty && house.mac.onBegin == nil && !house.desk.isSpeaking)
        #expect(await eventually { house.voice.resets == 2 } && house.desk.isResting)
    }

    @Test func mutedItSaysNothingAndForgetsIt() async throws {
        let house = try House()
        defer { house.end() }
        #expect(await house.isReady())
        #expect(house.desk.commands.map { $0.isThere() } == [true, false])
        house.voice.holdsPlaying = true
        _ = await house.ask()
        #expect(await eventually { house.voice.isHeld })
        house.desk.commands[0].action()
        #expect(await eventually { house.desk.isResting } && house.voice.said == [] && house.preferences.voice.isMuted && house.desk.commands.map { $0.isThere() } == [false, true])
        await house.tell(("t", .waiting))
        #expect(await eventually { house.hub.signal.happenings.count == 1 } && house.desk.isResting && house.clock.sleeping == 0)
        house.desk.commands[1].action()
        house.pass(1)
        #expect(house.desk.isResting && !house.preferences.voice.isMuted && house.voice.begun.count == 1)
    }
}

private extension Session.Activity { static let finishedOnce = Session.Activity.idle }
