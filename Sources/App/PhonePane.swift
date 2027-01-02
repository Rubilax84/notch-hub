import PhoneRelay
import SettingsWindow
import SwiftUI
import VisibleText

extension SettingsPane {
    static func phone(_ desk: PhoneDesk) -> SettingsPane {
        SettingsPane(title: "Notifications", symbol: "bell.badge") { PhonePane(desk: desk, connection: desk.connection, choices: desk.choices) }
    }
}

private struct PhonePane: View {
    let desk: PhoneDesk
    let connection: PhoneConnection
    @Bindable var choices: PhoneChoices

    var body: some View {
        Form {
            Section {
                switch connection.state {
                case .unknown: EmptyView()
                case .none, .asking, .checking: ConnectRow(connection: connection)
                case .offered(let link): OfferRow(link: link, connection: connection)
                case .connected(let name): ConnectedRows(desk: desk, sender: desk.sender, choices: choices, name: name)
                }
            } footer: {
                Text("Only while you are away: the screen is locked, or nobody has used this Mac for 5 minutes. A Mac that is asleep sends nothing. Notifications go through our server and Telegram, which keeps them, without end-to-end encryption.")
                    .foregroundStyle(.secondary)
            }
            if case .connected = connection.state {
                if choices.isOn {
                    Section {
                        SwitchRow("When an Agent Needs You", "It asks for permission, has a question or a plan.", isOn: $choices.whenNeeded)
                        SwitchRow("When an Agent Has Stopped", "An error or a limit. Codex does not tell of it.", isOn: $choices.whenStopped)
                        SwitchRow("When a Build Fails or a Review Is Asked For", "On GitHub and GitLab. At most one message an hour.", isOn: $choices.whenCode)
                        SwitchRow("When envai Stops a Start", "An agent cannot start until you have looked.", isOn: $choices.whenStart)
                    }
                    Section {
                        SwitchRow("Send Names of Sessions", "A name may tell what the conversation is about. It goes through our server and Telegram.", isOn: $choices.sendsSessions)
                        SwitchRow("Send Names of Projects", "Only names of one to three plain words.", isOn: $choices.sendsNames)
                        SwitchRow("Send Questions", "What an agent asks you, in its own words, whatever is in them. It goes through our server and Telegram.", isOn: $choices.sendsQuestions)
                    }
                }
                Section {} footer: { Button("Disconnect") { connection.disconnect() } }
            }
        }
        .onChange(of: [choices.whenNeeded, choices.whenStopped, choices.whenCode, choices.whenStart]) { desk.chosen() }
        .task { await desk.look() }
        .onDisappear { desk.leave() }
    }
}

private struct ConnectRow: View {
    let connection: PhoneConnection

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Notifications in Telegram")
                Text("A bot writes to you when an agent, a build or a review needs you.").font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            switch connection.state {
            case .asking: Button("Cancel") { connection.cancel() }
            case .checking: ProgressView().controlSize(.small).accessibilityLabel("Asking the server")
            default: Button("Connect Telegram") { connection.connect() }
            }
        }
        .padding(.vertical, 2)
        if let trouble = connection.trouble { FaceLine(face: PhoneFace(trouble)) }
    }
}

/// The link, for this Mac and for a phone.
private struct OfferRow: View {
    let link: URL
    let connection: PhoneConnection
    @State private var picture: CGImage?

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Press Start in Telegram")
                Text("Open it on this Mac, or point the camera of your phone at the code. The link works once, within 15 minutes.")
                    .font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                HStack {
                    Button("Open Telegram") { NSWorkspace.shared.open(link) }.buttonStyle(.borderedProminent)
                    Button("Cancel") { connection.cancel() }
                }
            }
            Spacer(minLength: 0)
            ZStack {
                Color.white
                if let picture { Image(decorative: picture, scale: 1).resizable().interpolation(.none) }
            }
            .frame(width: 148, height: 148)
            .clipShape(.rect(cornerRadius: 8))
            .accessibilityElement()
            .accessibilityLabel("QR code of the link")
        }
        .padding(.vertical, 4)
        .task(id: link) { picture = await LinkPicture.make(of: link) }
        if let trouble = connection.trouble { FaceLine(face: PhoneFace(trouble)) }
    }
}

private struct ConnectedRows: View {
    let desk: PhoneDesk
    let sender: PhoneSender
    let choices: PhoneChoices
    let name: String?

    var body: some View {
        SwitchRow("Notifications in Telegram", name.map { "Connected to \($0.visibleInLine)." } ?? "Connected.", isOn: Binding { choices.isOn } set: { desk.turn(on: $0) })
        HStack {
            FaceLine(face: PhoneFace(isTesting: sender.isTesting, sender.failure, taken: choices.taken))
            Button("Send Test Notification") { sender.sendTest() }.disabled(sender.isTesting)
        }
    }
}

private struct FaceLine: View {
    let face: PhoneFace

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: "circle.fill").font(.system(size: 7)).foregroundStyle(face.light.color).baselineOffset(1.5).accessibilityHidden(true)
            Text(face.words).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 12)
        }
    }
}
