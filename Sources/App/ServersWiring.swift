import AgentsFeature
import ClaudeAdapter
import ClaudeLink
import CodexAdapter
import CodexLink
import Core
import Foundation
import HookRequests
import MacNews
import RemoteHosts
import ServerSetup
import SSHLine

/// All that has to do with other computers. Until the user adds one, nothing of it runs.
@MainActor
struct Servers {
    let store: ServerStore
    let connections = ServerConnections()
    private let ssh: SSHProgram

    /// `nil` without the helpers, as in an app that was built without them.
    init?(_ preferences: Preferences, shelf: Shelf = Shelf(), ssh: SSHProgram = SSHProgram()) {
        guard let installer = ServerInstaller(folder: shelf.folder.appending(path: "remote"), agents: [.claude, .codex], shell: SSHShell(ssh)) else { return nil }
        self.ssh = ssh
        store = ServerStore(preferences, installer: installer)
    }

    /// Brings the sessions into the list and the requests to the broker, for as long as it runs.
    func follow(answeredBy engine: RequestEngine, _ sessions: AgentsStore) async {
        await connections.follow({ store.wanted }) { [lines = SSHLines(ssh), store] host, tell in
            let nudge = Nudge(), hearing = Task { for await _ in NetworkNews().chances() { nudge.tell() } }
            defer { hearing.cancel() }
            await engine.serve(host, over: lines, nudge: nudge, sessions) { state in
                tell(state)
                if state.wasReached { Task { @MainActor in store.reached(host) } }
            }
        }
    }

    /// When the app ends, nobody would wait for the rest.
    func end() { ssh.endAll() }
}

extension RequestEngine {
    /// The agents on one server: their sessions, and their requests, which wait behind the same gate as those from here.
    func serve(_ host: RemoteHost, over lines: any RemoteLines, nudge: Nudge = Nudge(), _ sessions: AgentsStore, tell: @escaping @Sendable (RemoteState) -> Void) async {
        let claude = RemoteClaudeSessions(of: .claude.on(host)), codex = RemoteCodexSessions(of: .codex.on(host), asks: asks, stopped: stops.tell)
        // Codex's past the broker, as on this Mac.
        let showing = [Task { await sessions.follow(watching(claude)) }, Task { await sessions.follow(codex) }]
        await RemoteServer(host, over: lines, nudge: nudge, tell: tell).run { [broker, stops, modes, asks] link in
            let dialects: [any HookDialect] = [ClaudeDialect(source: claude.source, home: link.home, links: .ofServer(home: link.home), modes: modes), CodexDialect(source: codex.source, home: link.home, links: .ofServer(home: link.home))]
            let requests = ObservedRequestSource(HookRequestSource(connections: link.requests, dialects: dialects)) { asks.hear($0) }
            async let asking: Void = broker.follow(requests)
            async let listing: Void = claude.follow(link.sessions)
            async let holding: Void = codex.follow(link.heldSessions)
            async let hearing: Void = {
                for await message in link.notices {
                    guard let notice = ClaudeNotice(message) else { continue }
                    ModeSeen(claude: notice, of: claude.source).map(modes.tell)
                    TurnStop(claude: notice, of: claude.source).map(stops.tell)
                }
            }()
            _ = await (asking, listing, holding, hearing)
            modes.forget(claude.source) // they may be changed while nobody hears of it
            asks.forget(codex.source)
        }
        for task in showing {
            task.cancel()
            await task.value
        }
        for source in [claude.source, codex.source] { sessions.forget(source) }
    }
}

private extension AgentSource {
    func on(_ host: RemoteHost) -> AgentSource { AgentSource(name: name, computer: host.name) }
}
