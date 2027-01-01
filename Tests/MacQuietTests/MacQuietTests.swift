import Announcing
import AppKit
@testable import MacQuiet
import Testing
import TestSupport

@MainActor
struct MacQuietTests {
    private final class Mac: @unchecked Sendable { // read by one test, and off the main thread while that waits
        var sound: Set<Quiet.Reason> = []
        var session: [String: Any]? = [kCGSessionOnConsoleKey as String: true]
        var hasVoiceOver = false
        var now = ContinuousClock.now
        var wasAskedOnMain = false
    }

    private let mac = Mac(), workspace = NotificationCenter(), everywhere = NotificationCenter()

    private func quiet() -> MacQuiet {
        MacQuiet(.init(
            sound: { [mac] in
                mac.wasAskedOnMain = Thread.isMainThread
                return mac.sound
            }, session: { [mac] in mac.session }, hasVoiceOver: { [mac] in mac.hasVoiceOver }, now: { [mac] in mac.now }
        ), workspace: workspace, everywhere: everywhere)
    }

    @Test func anOrdinaryMacAsksForNoQuiet() async {
        let quiet = quiet()
        #expect(await quiet.quiet() == Quiet())
        #expect(!mac.wasAskedOnMain)
        mac.session = nil
        #expect(await quiet.quiet() == Quiet(), "what nobody tells is no reason")
    }

    @Test func eachReasonIsFound() async {
        let quiet = quiet()
        mac.session = ["CGSSessionScreenIsLocked": true, kCGSessionOnConsoleKey as String: true]
        #expect(await quiet.quiet().reasons == [.locked])
        mac.session = [kCGSessionOnConsoleKey as String: false]
        #expect(await quiet.quiet().reasons == [.away])
        (mac.session, mac.hasVoiceOver) = (nil, true)
        #expect(await quiet.quiet().reasons == [.voiceOver])
        mac.sound = [.call, .noSound]
        #expect(await quiet.quiet().reasons == [.voiceOver, .call, .noSound])
        #expect(await quiet.isInCall())
        mac.sound = [.noSound]
        #expect(await !quiet.isInCall())
    }

    @Test func theMacSleepsAndHasJustWoken() async {
        let quiet = quiet()
        var begun = 0
        quiet.start { begun += 1 }
        workspace.post(name: NSWorkspace.willSleepNotification, object: nil)
        #expect(await quiet.quiet().reasons == [.asleep])
        #expect(begun == 1)
        mac.now += .seconds(3600)
        workspace.post(name: NSWorkspace.didWakeNotification, object: nil)
        mac.now += .milliseconds(9999)
        #expect(await quiet.quiet().reasons == [.asleep])
        mac.now += .milliseconds(1)
        #expect(await quiet.quiet().reasons == [])
        #expect(begun == 1, "waking ends nothing")
    }

    @Test func aQuietThatBeginsIsToldAtOnceUntilStopped() async {
        let quiet = quiet()
        var begun = 0
        quiet.start { begun += 1 }
        quiet.start { begun += 1 } // only the last one hears
        everywhere.post(name: Notification.Name("com.apple.screenIsLocked"), object: nil)
        workspace.post(name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        #expect(begun == 2)
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidBecomeActiveNotification] { workspace.post(name: name, object: nil) }
        #expect(begun == 2, "dark displays are no reason")
        workspace.post(name: NSWorkspace.willSleepNotification, object: nil)
        quiet.stop()
        everywhere.post(name: Notification.Name("com.apple.screenIsLocked"), object: nil)
        #expect(begun == 3)
        #expect(await quiet.quiet() == Quiet(), "what was told before counts no more")
    }
}

struct MacSoundTests {
    private let output = MacSound.Output(isMuted: false, volume: 0.5)
    private func reasons(_ recorders: [MacSound.Recorder] = [], through output: MacSound.Output?) -> Set<Quiet.Reason> { MacSound(recorders: recorders, output: output).reasons { $0 == 7 } }

    @Test func somebodyElseWhoRecordsIsACall() {
        #expect(reasons(through: output) == [])
        #expect(reasons([.init(process: 5, bundle: "us.zoom.xos")], through: output) == [.call] && reasons([.init(process: 5, bundle: nil)], through: output) == [.call])
        #expect(reasons([.init(process: 7, bundle: nil)], through: output) == [], "our own program")
        #expect(reasons(MacSound.listeners.map { .init(process: 5, bundle: $0) }, through: output) == [], "who only waits for its name")
        #expect(reasons([.init(process: 7, bundle: nil), .init(process: 5, bundle: "us.zoom.xos")], through: output) == [.call])
    }

    @Test func nothingIsHeardWithoutAnOutputOrWithItTurnedDown() {
        #expect(reasons(through: nil) == [.noSound])
        #expect(reasons(through: .init(isMuted: true, volume: 0.5)) == [.noSound] && reasons(through: .init(isMuted: false, volume: 0)) == [.noSound])
        #expect(reasons(through: .init(isMuted: nil, volume: nil)) == [] && reasons(through: .init(isMuted: nil, volume: 0.01)) == [], "a display may have neither")
    }

    /// Only that it answers: what it says is another matter on each Mac.
    @Test func thisMacCanBeAsked() {
        let sound = MacSound()
        #expect(!sound.recorders.contains { $0.process == getpid() } && sound.reasons.isSubset(of: [.call, .noSound]))
    }
}
