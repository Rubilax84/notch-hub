import RemoteHosts
import SettingsWindow
import SwiftUI

extension SettingsPane {
    /// `isRunning` tells whether the sessions are in the hub at all.
    static func servers(_ store: ServerStore, _ connections: ServerConnections, isRunning: @escaping () -> Bool) -> SettingsPane {
        SettingsPane(title: "Servers", symbol: "server.rack") { ServersPane(store: store, connections: connections, isRunning: isRunning) }
    }
}

private struct ServersPane: View {
    /// The window is as tall as its pane. More than these are scrolled.
    private static let most = 5, tallest: CGFloat = 460

    let store: ServerStore
    let connections: ServerConnections
    let isRunning: () -> Bool
    @State private var adding: Server?
    @State private var removing: Server?

    var body: some View {
        Form {
            Section {
                if store.all.isEmpty { Text("Add a server to see the sessions of Claude Code on it, and to answer them from the notch.").foregroundStyle(.secondary) }
                ForEach(store.all) { server in
                    ServerRow(server: server, face: ServerFace(server, store.steps[server.host], connections.states[server.host])) {
                        store.turn(server.host, on: $0)
                    } act: { action in
                        switch action {
                        case .setUp: store.setUp(server.host)
                        case .connect: connections.retry(server.host)
                        case .cancel: store.cancel(server.host)
                        }
                    } remove: { removing = server }
                }
            }
            Section {
                NewServer(store: store) { adding = Server(host: $0) }
            } footer: {
                Text(isRunning() ? "Notch Hub signs in with your own ssh settings. A server that asks for a password is not reached." : "Sessions is off in Plugins.")
                    .foregroundStyle(.secondary)
            }
        }
        .disabled(!isRunning())
        .frame(height: store.all.count > Self.most ? Self.tallest : nil)
        .sheet(item: $adding) { server in
            SetUpSheet(name: server.host.name) { store.setUp(server.host) }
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
            Text("\(ServerFace(server, store.steps[server.host], nil).detail) Without the server the files stay there: ~/.notch-hub, and the plugin “notch-hub-remote” in Claude Code.")
        }
    }

    /// One that could not be removed.
    private var left: Server? { store.all.first { if case .notRemoved = store.steps[$0.host] { true } else { false } } }
}

private struct ServerRow: View {
    let server: Server
    let face: ServerFace
    let turn: (Bool) -> Void
    let act: (ServerFace.Action) -> Void
    let remove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                SwitchRow(server.host.name, face.detail, isOn: Binding { server.isOn } set: { turn($0) })
                Button("Remove \(server.host.name)", systemImage: "minus.circle", action: remove)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Remove")
            }
            .disabled(face.action == .cancel)
            if let action = face.action {
                Button(action.rawValue) { act(action) }.accessibilityLabel("\(action.rawValue), \(server.host.name)")
            }
        }
    }
}

/// The name of one to add.
private struct NewServer: View {
    let store: ServerStore
    let add: (RemoteHost) -> Void
    @State private var typed = ""

    var body: some View {
        HStack {
            TextField("Server", text: $typed, prompt: Text("Name, as after “ssh”")).autocorrectionDisabled().onSubmit(submit)
            Button("Add…", action: submit).disabled(host == nil)
        }
        if let problem { Text(problem).font(.subheadline).foregroundStyle(.secondary) }
    }

    private var host: RemoteHost? { if case .new(let host) = store.read(typed) { host } else { nil } }

    private var problem: String? {
        switch store.read(typed) {
        case .known: "It is in the list."
        case .noName where !typed.isEmpty: "Type its name as you do after “ssh”, with nothing before or after it."
        case .new, .noName: nil
        }
    }

    private func submit() {
        guard let host else { return }
        typed = ""
        add(host)
    }
}

/// Says exactly what is put on a server, before anything is.
struct SetUpSheet: View {
    let name: String
    let setUp: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Set up “\(name)”?").font(.headline).lineLimit(1).truncationMode(.middle)
            Text("Notch Hub signs in with ssh and puts there, for your user alone:")
            VStack(alignment: .leading, spacing: 10) {
                part("folder", "~/.notch-hub", "A small helper program, and the files of its plugin.")
                part("puzzlepiece.extension", "notch-hub-remote", "The plugin. Claude Code there takes it in by its own commands, and starts the helper when it asks for permission.")
            }
            Text("While this Mac is connected, the helper sends it the list of Claude’s sessions and what Claude asks for. What you allow in the notch then runs on the server. “Remove” takes all of it away.")
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Set Up") {
                    dismiss()
                    setUp()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(20)
        .frame(width: 420)
    }

    private func part(_ symbol: String, _ title: String, _ words: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol).frame(width: 20).foregroundStyle(.secondary).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontDesign(.monospaced)
                Text(words).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private extension String {
    /// The title of a question cannot cut itself.
    var shortened: String { count > 40 ? "\(prefix(20))…\(suffix(19))" : self }
}
