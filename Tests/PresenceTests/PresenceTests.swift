import Foundation
@testable import Presence
import Testing

@MainActor
struct PresenceTests {
    @Test func itTellsWhatTheMacSays() {
        var session: [String: Any]?, idle = 0.0
        let presence = MacPresence(.init(session: { session }, idle: { idle }), NotificationCenter())
        #expect(presence.absence() == Absence(isLocked: false, idle: .zero), "a session on no screen is not a locked one")
        (session, idle) = (["CGSSessionScreenIsLocked": true], 12.5)
        #expect(presence.absence() == Absence(isLocked: true, idle: .milliseconds(12500)))
        (session, idle) = (["CGSSessionScreenIsLocked": false], -1)
        #expect(presence.absence() == Absence(isLocked: false, idle: .zero))
        session = ["CGSSessionScreenIsLocked": "sideways"]
        #expect(!presence.absence().isLocked)
    }

    /// The way with other programs' notices is another one than that of our own.
    @Test(arguments: [true, false]) func itHearsOfTheLockFromStartToStop(isOfEverybody: Bool) async {
        let center = isOfEverybody ? DistributedNotificationCenter.default() : NotificationCenter(), name = Notification.Name("invented.notch-hub.\(UUID().uuidString)")
        let presence = MacPresence(.init(session: { nil }, idle: { 0 }), center, name: name)
        var locks = 0
        func post() async {
            center.post(name: name, object: nil)
            try? await Task.sleep(for: .milliseconds(isOfEverybody ? 300 : 0))
        }
        await post()
        presence.start { locks += 1 }
        presence.start { locks += 1 }
        await post()
        for _ in 0..<50 where locks == 0 { try? await Task.sleep(for: .milliseconds(100)) } // a busy Mac is late
        #expect(locks == 1, "started twice it is told once")
        presence.stop()
        await post()
        #expect(locks == 1)
    }

    /// That the words of macOS are the right ones only a locked screen shows. Here: it answers at all.
    @Test func thisMacCanBeAsked() {
        let absence = MacPresence().absence()
        #expect(absence.idle >= .zero && absence.idle < .seconds(10 * 365 * 86_400))
        #expect(MacSession.screenIsLocked.rawValue == "com.apple.screenIsLocked")
    }
}
