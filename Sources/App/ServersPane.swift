import RemoteHosts
import SettingsWindow
import SwiftUI

extension SettingsPane {
    /// `isRunning` tells whether the sessions are in the hub at all.
    /// `names` are those that `ssh` knows, to choose from.
    static func servers(
        _ store: ServerStore, _ connections: ServerConnections, names: @escaping @Sendable () -> [RemoteHost] = { [] }, isRunning: @escaping () -> Bool
    ) -> SettingsPane {
        SettingsPane(title: "Servers", symbol: "server.rack") { ServersPane(store: store, connections: connections, names: names, isRunning: isRunning) }
    }
}

private struct ServersPane: View {
    /// The window is as tall as its pane. More than these are scrolled.
    private static let most = 5, tallest: CGFloat = 460

    let store: ServerStore
    let connections: ServerConnections
    let names: @Sendable () -> [RemoteHost]
    let isRunning: () -> Bool
    @State private var isAdding = false
    @State private var known: [RemoteHost] = []
    @State private var removing: Server?

    var body: some View {
        Form {
            Section {
                if store.all.isEmpty { NoServers() }
                ForEach(store.all) { server in
                    ServerRow(server: server, face: ServerFace(server, store.steps[server.host], connections.states[server.host], isSessionsOn: isRunning()), canSetUp: isRunning()) {
                        store.turn(server.host, on: $0)
                    } act: { action in
                        switch action {
                        case .setUp, .update: store.setUp(server.host)
                        case .connect: connections.retry(server.host)
                        case .cancel: store.cancel(server.host)
                        }
                    } remove: { if server.mayHoldOurs { removing = server } else { store.remove(server.host) } }
                }
            } footer: {
                HStack(alignment: .firstTextBaseline) {
                    Text(isRunning() ? "Notch Hub signs in with your own ssh settings and keys." : "Sessions is off in Plugins.").foregroundStyle(.secondary)
                    Spacer()
                    Button("Add Server…") { isAdding = true }.disabled(!isRunning())
                }
            }
        }
        .frame(height: store.all.count > Self.most ? Self.tallest : nil)
        .task(id: isAdding) { known = await Task.detached { [names] in names() }.value }
        .sheet(isPresented: $isAdding) {
            AddServerSheet(store: store, known: store.others(of: known))
        }
        .confirmationDialog("Remove “\(removing?.host.name.shortened ?? "")”?", isPresented: Binding { removing != nil } set: { if !$0 { removing = nil } }, presenting: removing) { server in
            Button("Remove", role: .destructive) { store.remove(server.host) }
        } message: { _ in
            Text("The helper and its plugin are taken away from the server.")
        }
        .alert("Files are still on “\(left?.host.name.shortened ?? "")”", isPresented: Binding { left != nil } set: { _ in }, presenting: left) { server in
            Button("Take It off the List", role: .destructive) { store.forget(server.host) }
            Button("Keep It", role: .cancel) { store.keep(server.host) }
        } message: { server in
            Text("\(ServerFace(server, store.steps[server.host], nil).detail) Without the server the files stay there: ~/.notch-hub, and the plugin “notch-hub-remote” in Claude Code and Codex.")
        }
    }

    /// One that could not be removed.
    private var left: Server? { store.all.first { if case .notRemoved = store.steps[$0.host] { true } else { false } } }
}

private struct ServerRow: View {
    let server: Server
    let face: ServerFace
    /// While Sessions is off it can only be removed.
    let canSetUp: Bool
    let turn: (Bool) -> Void
    let act: (ServerFace.Action) -> Void
    let remove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                SwitchRow(server.host.name, face.detail, light: face.light, isOn: Binding { server.isOn } set: { turn($0) }).disabled(!canSetUp)
                Menu {
                    Button("Set Up Again", systemImage: "arrow.clockwise") { act(.setUp) }.disabled(!canSetUp) // also for an agent that has been installed there since
                    Button(server.mayHoldOurs ? "Remove…" : "Remove", systemImage: "trash", role: .destructive, action: remove)
                } label: {
                    Label("More about \(server.host.name)", systemImage: "ellipsis.circle").labelStyle(.iconOnly)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("More")
            }
            .disabled(face.action == .cancel)
            if let action = face.action {
                Button(action.rawValue) { act(action) }.accessibilityLabel("\(action.rawValue), \(server.host.name)")
            }
        }
    }
}

/// What stands in the place of the list until there is one.
private struct NoServers: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "server.rack").font(.system(size: 28)).foregroundStyle(.secondary).accessibilityHidden(true)
            Text("No Servers").font(.headline)
            Text("See Claude Code and Codex on a Linux server or another Mac in the notch, and answer them from there.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

private extension String {
    /// The title of a question cannot cut itself.
    var shortened: String { count > 40 ? "\(prefix(20))…\(suffix(19))" : self }
}
