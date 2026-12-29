import SwiftUI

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
