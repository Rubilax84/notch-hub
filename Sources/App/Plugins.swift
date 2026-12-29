import HubKit
import Observation
import SwiftUI

/// A module as the user sees it in the settings, and how to make it.
@MainActor
struct Plugin: Identifiable {
    /// The settings remember it by this: it never changes.
    let id: String
    let name: String
    let symbol: String
    let color: Color
    let summary: String
    let make: () -> HubModule
    /// Called before it is taken out of the hub.
    var willEnd: () -> Void = {}
}

/// Which plugins are on. One that is off is not there at all: it reads nothing and draws nothing.
@MainActor @Observable
final class Plugins {
    /// In the order of the hub.
    let all: [Plugin]
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private var made: [String: HubModule] = [:]
    /// Hears of the modules after each change.
    @ObservationIgnored var onChange: ([HubModule]) -> Void = { _ in }

    init(_ all: [Plugin], _ preferences: Preferences) {
        self.all = all
        self.preferences = preferences
        for plugin in all where isOn(plugin.id) { made[plugin.id] = plugin.make() }
    }

    var modules: [HubModule] { all.compactMap { made[$0.id] } }

    func isOn(_ id: String) -> Bool { !preferences.pluginsOff.contains(id) }

    /// What it is for or, while it is on, what it lacks for that.
    func summary(of plugin: Plugin) -> String { (isOn(plugin.id) ? made[plugin.id]?.lack() : nil) ?? plugin.summary }

    func turn(_ plugin: Plugin, on: Bool) {
        guard isOn(plugin.id) != on else { return }
        if on {
            preferences.pluginsOff.remove(plugin.id)
            made[plugin.id] = plugin.make()
        } else {
            preferences.pluginsOff.insert(plugin.id)
            plugin.willEnd()
            made[plugin.id] = nil
        }
        onChange(modules)
    }
}
