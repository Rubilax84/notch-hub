import AgentsFeature
import ClaudeAdapter
import ClaudeLink
import Core
import Foundation
import HookRequests
import RemoteHosts
import SSHLine

/// All that has to do with other computers. Until the user adds one, nothing of it runs.
@MainActor
struct Servers {
    let store: ServerStore
    let connections = ServerConnections()
    private let ssh: SSHProgram

    /// `nil` without the helpers, as in an app that was built without them.
    init?(_ preferences: Preferences, shelf: Shelf = Shelf(), ssh: SSHProgram = SSHProgram()) {
        guard let installer = ClaudeServerInstaller(folder: shelf.folder.appending(path: "remote"), shell: SSHShell(ssh)) else { return nil }
        self.ssh = ssh
        store = ServerStore(preferences, installer: installer)
    }

    /// Brings the sessions into the list and the requests to the broker, for as long as it runs.
    func follow(answeredBy engine: RequestEngine, _ sessions: AgentsStore) async {
        await connections.follow({ store.wanted }) { [lines = SSHLines(ssh)] host, tell in
            await engine.serve(host, over: lines, sessions, tell: tell)
        }
    }

    /// When the app ends, nobody would wait for the rest.
    func end() { ssh.endAll() }
}

extension RequestEngine {
    /// Claude Code on one server: its sessions, and its requests, which wait behind the same gate as those from here.
    func serve(_ host: RemoteHost, over lines: any RemoteLines, _ sessions: AgentsStore, tell: @escaping @Sendable (RemoteState) -> Void) async {
        let source = AgentSource(name: AgentSource.claude.name, computer: host.name), list = RemoteClaudeSessions(of: source)
        let showing = Task { await sessions.follow(watching(list)) }
        await RemoteServer(host, over: lines, tell: tell).run { [broker] link in
            async let asking: Void = broker.follow(HookRequestSource(connections: link.requests, dialects: [ClaudeDialect(source: source, home: link.home)]))
            async let listing: Void = list.follow(link.sessions)
            _ = await (asking, listing)
        }
        showing.cancel()
        await showing.value
        sessions.forget(source)
    }
}
