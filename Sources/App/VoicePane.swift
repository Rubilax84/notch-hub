import SettingsWindow
import SwiftUI
import VoiceModel

extension SettingsPane {
    static func voice(_ desk: VoiceDesk) -> SettingsPane {
        SettingsPane(title: "Voice", symbol: "speaker.wave.2") { VoicePane(desk: desk, choices: desk.choices) }
    }
}

private struct VoicePane: View {
    let desk: VoiceDesk
    @Bindable var choices: VoiceChoices
    @State private var isRemoving = false

    var body: some View {
        Form {
            Section {
                SwitchRow("Say Aloud What Happens", "In English, by a natural voice.", isOn: Binding { choices.isOn } set: { desk.turn(on: $0) })
                if choices.isOn, let face = VoiceFace(desk.model, desk.trouble, desk.silence) { StandingRow(desk: desk, face: face) }
            } footer: {
                Text("Speech is made on this Mac and played through its current output. Others in the room or in shared audio may hear it.")
                    .foregroundStyle(.secondary)
            }
            if desk.isSpeaking {
                Section {
                    ForEach(VoiceTopic.all) { topic in
                        SwitchRow(topic.name, topic.detail, isOn: Binding { choices.has(topic) } set: { choices.set(topic, $0) })
                    }
                }
                Section {
                    SwitchRow("Say Names of Projects", "Also servers, apps, logins and what a question is about.", isOn: $choices.saysNames)
                }
            }
            if desk.model == .ready {
                Section {} footer: { Button("Remove the Voice from This Mac…") { isRemoving = true } }
            }
        }
        .task {
            await desk.look()
            // Whatever made it silent may be over when the user comes back.
            for await _ in NotificationCenter.default.notifications(named: NSWindow.didBecomeKeyNotification).map({ _ in () }) { await desk.look() }
        }
        .confirmationDialog("Remove the voice from this Mac?", isPresented: $isRemoving) {
            Button("Remove", role: .destructive) { desk.remove() }
        } message: {
            Text("Nothing is said aloud any more. To turn it on again, the voice has to be downloaded again, 164 MB.")
        }
    }
}

/// How it stands now, with the one thing that can be done about it.
private struct StandingRow: View {
    let desk: VoiceDesk
    let face: VoiceFace

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Image(systemName: "circle.fill").font(.system(size: 7)).foregroundStyle(face.light.color).baselineOffset(1.5).accessibilityHidden(true)
                Text(face.words).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 12)
                if let action = face.action { Button(action.rawValue) { act(action) } }
                if percent != nil { Button("Cancel") { desk.cancelFetch() } }
                if desk.isSpeaking, desk.trouble?.lasts != true { Button("Play Example") { desk.sayExample() }.disabled(desk.isSayingExample) }
            }
            if let percent { ProgressView(value: Double(percent), total: 100).accessibilityLabel("Downloading the voice") }
        }
    }

    private var percent: Int? { if case .fetching(let percent) = desk.model { percent } else { nil } }

    private func act(_ action: VoiceFace.Action) {
        switch action {
        case .fetch, .fetchAgain: desk.fetch()
        case .tryAgain: if desk.model == .ready { desk.tryAgain() } else { desk.fetch() }
        case .unmute: desk.mute(false)
        }
    }
}
