import Foundation
import NotchShell
import Observation
import PhoneRelay
import Presence
import Reaching

/// Has the phone told of what happens, if the user wants it and a chat is connected. Otherwise nobody tells it anything, and nothing of it runs.
@MainActor @Observable
final class PhoneDesk {
    let choices: PhoneChoices
    let connection: PhoneConnection
    let sender: PhoneSender

    @ObservationIgnored private let reacher: Reacher
    @ObservationIgnored private let audience: PhoneAudience
    @ObservationIgnored private weak var hub: (any HubToJoin)?
    @ObservationIgnored private var isListening = false

    init(
        _ choices: PhoneChoices, _ line: any PhoneLine, _ keeper: any LinkKeeping, _ presence: any PresenceSource,
        time: Reacher.Time = .init(), pace: PhoneConnection.Pace = .init(), now: @escaping () -> Date = { .now }
    ) {
        let connection = PhoneConnection(line, keeper, pace: pace), sender = PhoneSender(line, connection, choices, now: now)
        (self.choices, self.connection, self.sender) = (choices, connection, sender)
        reacher = Reacher(presence, time: time, told: choices.told, keep: { choices.told = $0 }, isWanted: choices.wants) { await sender.send($0) }
        audience = PhoneAudience(reacher)
        connection.onChange = { [weak self] in self?.changed($0) }
    }

    /// Nothing waits to be sent.
    var isResting: Bool { reacher.isResting }

    /// Whoever is away hears of builds and reviews.
    var tellsOfCode: Bool { isListening && choices.whenCode }

    /// From now on it tells of the hub, if it is on. It listens before it knows whether a chat is connected, or what happens meanwhile would be lost.
    func start(_ hub: some HubToJoin) {
        self.hub = hub
        guard choices.isOn else { return }
        settle()
        Task { await look() }
    }

    // MARK: What the settings do

    func look() async { await connection.load(isExpected: choices.isOn) }
    /// The settings are closed, or show something else.
    func leave() { connection.leave() }

    func turn(on: Bool) {
        choices.isOn = on
        settle()
    }

    /// One of the kinds was switched.
    func chosen() { reacher.chosen() }

    // MARK: How it stands

    private func changed(_ change: PhoneConnection.Change) {
        switch change {
        case .found: return
        case .begun: choices.isOn = true
        case .ended: if choices.isOn { choices.isOn = false }
        }
        sender.startOver()
        settle()
    }

    private func settle() {
        guard choices.isOn != isListening else { return }
        isListening = choices.isOn
        if isListening {
            reacher.start()
            hub?.join(audience)
        } else {
            hub?.leave(audience)
            reacher.stop()
        }
    }
}
