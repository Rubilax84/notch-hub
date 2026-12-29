import RemoteHosts
import SwiftUI

/// Asks for a server, as the Finder does: its name above, and below it those that `ssh` knows. It says exactly what is put there, before
/// anything is.
struct AddServerSheet: View {
    /// More than these are scrolled. Half of the next one then shows that there are more.
    private static let most = 5, row: CGFloat = 28
    /// What the list itself leaves free above its first row.
    private static let margin: CGFloat = 10, tallest = margin + (CGFloat(most) + 0.5) * row

    let store: ServerStore
    /// Those `ssh` knows and the list does not have yet.
    let known: [RemoteHost]
    @State var typed = ""
    @FocusState private var isTyping: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Add a Server").font(.headline)
                TextField("Server", text: $typed, prompt: Text("Name or user@address"))
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.large)
                    .autocorrectionDisabled()
                    .focused($isTyping)
                Text(problem ?? "What you type after “ssh” in a terminal.")
                    .font(.subheadline)
                    .foregroundStyle(problem == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.red))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !known.isEmpty { choice }
            WhatIsPutThere()
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Set Up", action: submit).keyboardShortcut(.defaultAction).disabled(host == nil)
            }
        }
        .padding(20)
        .frame(width: 440)
        .onAppear { isTyping = true }
    }

    private var choice: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("From your ssh settings").font(.subheadline).foregroundStyle(.secondary)
            List(known, id: \.self, selection: Binding { host } set: { if let chosen = $0 { typed = chosen.name } }) { host in
                Text(host.name).lineLimit(1).truncationMode(.middle)
                    .listRowSeparator(.hidden) // one short name to a row: the space between them is enough
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, Self.row)
            .frame(height: known.count > Self.most ? Self.tallest : CGFloat(known.count) * Self.row + 2 * Self.margin)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
            .clipShape(.rect(cornerRadius: 10))
        }
    }

    private var host: RemoteHost? { if case .new(let host) = store.read(typed) { host } else { nil } }

    private var problem: String? {
        switch store.read(typed) {
        case .known: "This server is in the list already."
        case .noName where !typed.isEmpty: "Only the name, without “ssh” and without options."
        case .new, .noName: nil
        }
    }

    private func submit() {
        guard let host else { return }
        dismiss()
        store.setUp(host)
    }
}

private struct WhatIsPutThere: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What Notch Hub puts there").font(.subheadline.weight(.semibold))
            part("folder", "A small helper in ~/.notch-hub", "While this Mac is connected, it sends the list of sessions and what Claude and Codex ask for.")
            part("puzzlepiece.extension", "The plugin “notch-hub-remote” in Claude Code and Codex",
                 "What you allow in the notch then runs on the server. At its next start Codex asks whether to trust the hook: it works once you do.")
            Text("“Remove” takes all of it away again.").font(.subheadline).foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func part(_ symbol: String, _ title: String, _ words: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol).frame(width: 20).foregroundStyle(.secondary).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(words).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
