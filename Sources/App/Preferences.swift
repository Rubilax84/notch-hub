import Core
import Foundation
import HubKit
import KeepAwake
import NotchShell
import Observation

/// What the user has chosen, kept by macOS. A value that is missing or makes no sense is the usual one.
@MainActor @Observable
final class Preferences {
    private enum Key {
        static let answers = "answersFromNotch", background = "showsBackgroundSessions", idle = "showsIdleSessions", capsule = "capsule", off = "pluginsOff", offersOff = "offersOff", servers = "servers", putAway = "putAway", told = "told", finished = "finishedTurns", awake = "keepAwake", light = "lightsUp", loadGlow = "glowsForLoad", afterPlan = "afterPlan"
        static let all = [answers, background, idle, capsule, off, offersOff, servers, putAway, awake, light, loadGlow, afterPlan]
    }

    var answers: Bool { didSet { defaults.set(answers, forKey: Key.answers) } }
    var showsBackground: Bool { didSet { defaults.set(showsBackground, forKey: Key.background) } }
    var showsIdle: Bool { didSet { defaults.set(showsIdle, forKey: Key.idle) } }
    var capsule: CapsuleRule { didSet { defaults.set(capsule.rawValue, forKey: Key.capsule) } }
    var lightsUp: Bool { didSet { defaults.set(lightsUp, forKey: Key.light) } }
    var glowsForLoad: Bool { didSet { defaults.set(glowsForLoad, forKey: Key.loadGlow) } }
    var afterPlan: AfterPlan { didSet { defaults.set(afterPlan.rawValue, forKey: Key.afterPlan) } }
    var keepAwake: AwakeChoice { didSet { defaults.set(keepAwake.rawValue, forKey: Key.awake) } }
    /// Those that are off, so that a new plugin is on. One that this version does not know keeps its place for another that does.
    var pluginsOff: Set<String> { didSet { defaults.set(pluginsOff.sorted(), forKey: Key.off) } }
    /// The agents that the user does not want to be asked about again.
    var offersOff: Set<String> { didSet { defaults.set(offersOff.sorted(), forKey: Key.offersOff) } }
    var servers: [Server] { didSet { defaults.set(try? JSONEncoder().encode(servers), forKey: Key.servers) } }
    /// What the user has seen and is done with, by the module that shows it. Ids and states only.
    @ObservationIgnored private var putAway: [String: [PutAway.Mark]] { didSet { defaults.set(try? JSONEncoder().encode(putAway), forKey: Key.putAway) } }
    /// What the notch has lit up for, so that a new start does not do it again. No names, only what tells one from another.
    @ObservationIgnored private var told: [String] { didSet { defaults.set(told, forKey: Key.told) } }
    /// Which sessions have a result to show, and of which it was put away. No names either.
    @ObservationIgnored private var finished: [TurnMarks.Mark] { didSet { defaults.set(try? JSONEncoder().encode(finished), forKey: Key.finished) } }
    let voice: VoiceChoices
    let phone: PhoneChoices
    /// Nothing had ever been chosen when the app was started.
    let isUntouched: Bool
    @ObservationIgnored private let defaults: UserDefaults

    init(_ defaults: UserDefaults = .standard) {
        self.defaults = defaults
        voice = VoiceChoices(defaults)
        phone = PhoneChoices(defaults)
        isUntouched = voice.isUntouched && phone.isUntouched && Key.all.allSatisfy { defaults.object(forKey: $0) == nil }
        answers = defaults.object(forKey: Key.answers) as? Bool ?? true
        showsBackground = defaults.object(forKey: Key.background) as? Bool ?? false
        showsIdle = defaults.object(forKey: Key.idle) as? Bool ?? false
        capsule = (defaults.object(forKey: Key.capsule) as? String).flatMap(CapsuleRule.init) ?? .whenBusy
        lightsUp = defaults.object(forKey: Key.light) as? Bool ?? true
        glowsForLoad = defaults.object(forKey: Key.loadGlow) as? Bool ?? true
        afterPlan = (defaults.object(forKey: Key.afterPlan) as? String).flatMap(AfterPlan.init) ?? .asked
        keepAwake = (defaults.object(forKey: Key.awake) as? String).flatMap(AwakeChoice.init) ?? .off
        offersOff = Set(defaults.object(forKey: Key.offersOff) as? [String] ?? [])
        servers = defaults.data(forKey: Key.servers).flatMap { try? JSONDecoder().decode([Server].self, from: $0) } ?? []
        putAway = defaults.data(forKey: Key.putAway).flatMap { try? JSONDecoder().decode([String: [PutAway.Mark]].self, from: $0) } ?? [:]
        told = defaults.object(forKey: Key.told) as? [String] ?? []
        finished = defaults.data(forKey: Key.finished).flatMap { try? JSONDecoder().decode([TurnMarks.Mark].self, from: $0) } ?? []
        pluginsOff = Set(defaults.object(forKey: Key.off) as? [String] ?? [])
    }

    var novelty: Novelty { Novelty(told) { [weak self] in self?.told = $0 } }

    var turnMarks: TurnMarks { TurnMarks(finished) { [weak self] in self?.finished = $0 } }

    func putAway(for module: String) -> PutAway { PutAway(putAway[module] ?? []) { [weak self] in self?.putAway[module] = $0 } }
}
