import Announcing
import Foundation
import LimitsFeature
import LoadFeature
import Observation
import SpokenWords

/// A kind of thing that the hub may speak of, as the settings have it.
struct VoiceTopic: Identifiable {
    let topic: Spoken.Topic
    let name: String
    let detail: String
    /// Before the user has chosen.
    var isUsual = true
    var id: String { topic.rawValue }

    /// Those that the modules name. One that is missing here is never said, for nobody could turn it off.
    static let all = [
        VoiceTopic(topic: .needed, name: "When You Are Needed", detail: "Requests, questions, plans and whatever else waits for you."),
        VoiceTopic(topic: .failed, name: "When Something Fails", detail: "An agent that has stopped, a build, a program."),
        VoiceTopic(topic: .done, name: "When Something Is Done", detail: "An agent or a program has finished."),
        VoiceTopic(topic: .load, name: "When the Mac Is Overloaded", detail: "With the name of the app that uses the most."),
        VoiceTopic(topic: .limits, name: "When a Limit Is Near", detail: "From 90 percent, and once it is used up."),
        VoiceTopic(topic: .news, name: "Other News", detail: "Reviews, conflicts, quarantine, new versions.", isUsual: false),
    ]
}

/// What the user has chosen for the voice, kept by macOS: switches and nothing else. A value that is missing or makes no sense is the usual one.
@MainActor @Observable
final class VoiceChoices {
    private enum Key { static let isOn = "speaks", isMuted = "voiceMuted", names = "voiceSaysNames", topics = "voiceTopics" }

    var isOn: Bool { didSet { defaults.set(isOn, forKey: Key.isOn) } }
    /// From the menu of the hub, for a while: nothing else changes.
    var isMuted: Bool { didSet { defaults.set(isMuted, forKey: Key.isMuted) } }
    var saysNames: Bool { didSet { defaults.set(saysNames, forKey: Key.names) } }
    /// Only those that were ever switched, so that what is usual may change with a version.
    private var topics: [String: Bool] { didSet { defaults.set(topics, forKey: Key.topics) } }
    /// Nothing had ever been chosen when the app was started.
    let isUntouched: Bool
    @ObservationIgnored private let defaults: UserDefaults

    init(_ defaults: UserDefaults) {
        self.defaults = defaults
        isUntouched = [Key.isOn, Key.isMuted, Key.names, Key.topics].allSatisfy { defaults.object(forKey: $0) == nil }
        isOn = defaults.object(forKey: Key.isOn) as? Bool ?? false
        isMuted = defaults.object(forKey: Key.isMuted) as? Bool ?? false
        saysNames = defaults.object(forKey: Key.names) as? Bool ?? true
        topics = defaults.object(forKey: Key.topics) as? [String: Bool] ?? [:]
    }

    func has(_ topic: VoiceTopic) -> Bool { topics[topic.id] ?? topic.isUsual }
    func set(_ topic: VoiceTopic, _ isOn: Bool) { topics[topic.id] = isOn }

    /// What may be said now. While the voice is muted that is nothing, and nothing is found out for it.
    var announced: Announcer.Choices {
        Announcer.Choices(topics: isMuted ? [] : Set(VoiceTopic.all.filter(has).map(\.topic)), saysNames: saysNames)
    }
}
