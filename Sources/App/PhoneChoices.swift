import Foundation
import Observation
import PhoneWords
import Reaching

/// What the user has chosen for the phone, kept by macOS: switches, when Telegram last took a message, and what it was told. With whom the hub is
/// connected is not here.
/// A value that is missing or makes no sense is the usual one.
@MainActor @Observable
final class PhoneChoices {
    private enum Key {
        static let isOn = "phoneIsOn", needed = "phoneWhenNeeded", stopped = "phoneWhenStopped", code = "phoneWhenCode", start = "phoneWhenStart", sessions = "phoneSendsSessions", names = "phoneSendsNames", questions = "phoneSendsQuestions", taken = "phoneTaken", told = "phoneTold"
        static let all = [isOn, needed, stopped, code, start, sessions, names, questions, taken, told]
    }

    var isOn: Bool { didSet { defaults.set(isOn, forKey: Key.isOn) } }
    var whenNeeded: Bool { didSet { defaults.set(whenNeeded, forKey: Key.needed) } }
    var whenStopped: Bool { didSet { defaults.set(whenStopped, forKey: Key.stopped) } }
    /// A failed build, or a review that is asked for.
    var whenCode: Bool { didSet { defaults.set(whenCode, forKey: Key.code) } }
    /// envai has stopped the start of an agent.
    var whenStart: Bool { didSet { defaults.set(whenStart, forKey: Key.start) } }
    /// Names of sessions. One that is told goes in place of the project's.
    var sendsSessions: Bool { didSet { defaults.set(sendsSessions, forKey: Key.sessions) } }
    /// Names of projects.
    var sendsNames: Bool { didSet { defaults.set(sendsNames, forKey: Key.names) } }
    /// What an agent asks, in its words.
    var sendsQuestions: Bool { didSet { defaults.set(sendsQuestions, forKey: Key.questions) } }
    /// When Telegram last took a message of this connection.
    var taken: Date? { didSet { defaults.set(taken, forKey: Key.taken) } }
    /// So that a new start does not tell it again. No names, only what tells one from another.
    @ObservationIgnored var told: Told { didSet { defaults.set(told.isEmpty ? nil : try? JSONEncoder().encode(told), forKey: Key.told) } }
    /// Nothing had ever been chosen when the app was started.
    let isUntouched: Bool
    @ObservationIgnored private let defaults: UserDefaults

    init(_ defaults: UserDefaults) {
        self.defaults = defaults
        isUntouched = Key.all.allSatisfy { defaults.object(forKey: $0) == nil }
        isOn = defaults.object(forKey: Key.isOn) as? Bool ?? false
        whenNeeded = defaults.object(forKey: Key.needed) as? Bool ?? true
        whenStopped = defaults.object(forKey: Key.stopped) as? Bool ?? true
        whenCode = defaults.object(forKey: Key.code) as? Bool ?? true
        whenStart = defaults.object(forKey: Key.start) as? Bool ?? true
        sendsSessions = defaults.object(forKey: Key.sessions) as? Bool ?? false
        sendsNames = defaults.object(forKey: Key.names) as? Bool ?? false
        sendsQuestions = defaults.object(forKey: Key.questions) as? Bool ?? false
        taken = defaults.object(forKey: Key.taken) as? Date
        told = defaults.data(forKey: Key.told).flatMap { try? JSONDecoder().decode(Told.self, from: $0) } ?? Told()
    }

    func wants(_ fact: PhoneFact) -> Bool {
        switch fact.thing {
        case .agent(_, .waits): whenNeeded
        case .agent(_, .failed): whenStopped
        case .agent(_, .test): true
        case .build, .review: whenCode
        case .start: whenStart
        }
    }
}
