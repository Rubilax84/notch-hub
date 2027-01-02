import HubKit
import HubStyle
import KeepAwake
import LoadFeature
import MacLoad
import SSHLine
import SessionOpening
import SettingsWindow
import UpdateFeature

extension [Plugin] {
    /// The order here is the order in the open hub. A new module is one more entry.
    @MainActor
    static func all(engine: RequestEngine, isAnsweringOff: Bool, _ preferences: Preferences, _ clients: KnownClients, _ servers: Servers?, _ running: RunningSessions, tellsOfCode: @escaping @MainActor @Sendable () -> Bool = { false }) -> [Plugin] {
        let limits = KnownLimits()
        return [
            Plugin(
                id: "agents", name: "Sessions", symbol: "sparkles", color: Palette.blue, summary: "Claude, Codex and Antigravity at work.",
                make: { .agents(answeredBy: engine, isAnsweringOff: isAnsweringOff, preferences, servers, running, limits) },
                willEnd: { engine.gate.set(.drawn, false) } // before the cards are gone from the screen
            ),
            Plugin(id: "load", name: "Mac", symbol: "cpu", color: Palette.cyan, summary: "Load, temperature and memory, and keeping it awake.") {
                .load(from: MacLoadSource(), uses: MacUseSource(), strains: MacStrainSource(), awake: AwakeKeeper(preferences, running), glows: { preferences.glowsForLoad })
            },
            Plugin(id: "limits", name: "Limits", symbol: "gauge.with.needle", color: Palette.purple, summary: "How much of their limits Claude, Codex and Antigravity have used.") { .limits(limits) },
            Plugin(id: "envai", name: "envai", symbol: "shield.lefthalf.filled", color: Palette.yellow, summary: "What envai keeps away from your agents.") {
                .envai(preferences.putAway(for: "envai")) { [gate = engine.gate] in gate.has(.shown) }
            },
            Plugin(id: "code", name: "Code", symbol: "chevron.left.forwardslash.chevron.right", color: Palette.green, summary: "Requests and builds on GitHub and GitLab.") { .code(preferences.putAway(for: "code"), isHeardElsewhere: tellsOfCode) },
            Plugin(id: "programs", name: "Programs", symbol: "square.stack.3d.up", color: Palette.pink, summary: "What other programs and scripts show.") { .programs(clients) },
        ]
    }
}

extension SettingsWindow {
    static func hub(_ plugins: Plugins, _ preferences: Preferences, _ clients: KnownClients, _ connections: [AgentConnection], _ answering: Answering, _ updates: UpdateStore?, _ servers: Servers?, _ running: RunningSessions, _ voice: VoiceDesk?, _ phone: PhoneDesk?) -> SettingsWindow {
        let login = OpenAtLogin(), tabs = TabAccess(.known)
        let first: [SettingsPane] = [.general(login, preferences, updates), .plugins(plugins), .sessions(preferences, answering, connections, running, tabs) { plugins.isOn("agents") }]
        let others = servers.map { [SettingsPane.servers($0.store, $0.connections, names: { SSHNames().all() }) { plugins.isOn("agents") }] } ?? []
        let telling = [voice.map(SettingsPane.voice), phone.map(SettingsPane.phone)].compactMap(\.self)
        return SettingsWindow(first + others + [.programs(clients) { plugins.isOn("programs") }] + telling, onClose: { phone?.leave() }) {
            login.refresh()
            Task { await tabs.look() }
            connections.forEach { connection in Task { await connection.store.look() } }
        }
    }
}
