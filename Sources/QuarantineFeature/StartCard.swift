import HubKit
import HubStyle
import NotchShell
import Quarantine
import SwiftUI

/// Whether an agent may start with files that could make it do harm.
struct StartCard: View {
    let store: StartStore
    @Environment(\.displayPlace) private var place

    var body: some View {
        ZStack(alignment: .top) {
            if let start = store.start { StartCardBody(start: start, store: store).id(start.id).transition(Motion.swap) }
        }
        .onChange(of: place, initial: true) { store.moved() }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { _ in store.moved() }
        .accessibilityElement(children: .contain)
    }
}

private struct StartCardBody: View {
    let start: StoppedStart
    let store: StartStore
    @State private var isRead = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            title.padding(12).frame(maxWidth: .infinity, alignment: .leading).onTile(.warning)
            ReadToItsEnd(isRead: $isRead) { StartDetails(start: start).padding(.horizontal, 6) }
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                button("Don't Start", isTrusted: false)
                button("Trust and Start", isTrusted: true).disabled(!isRead).accessibilityHint(isRead ? "" : "Read it to its end first")
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 16)
    }

    private var title: some View {
        HStack(spacing: 11) {
            Badge(QuarantineWords.symbol, QuarantinePage.plate, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "\(start.agent) waits to start").font(.system(size: 13.5, weight: .semibold))
                Text(verbatim: start.folder).font(.system(size: 11.5)).foregroundStyle(.quiet).truncationMode(.middle)
            }
            .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }

    private func button(_ title: String, isTrusted: Bool) -> some View {
        GuardedButton(title) { store.pressed(on: start) } pressEnded: { store.pressEnded() } click: { store.answer(start, isTrusted: isTrusted) }
    }
}

/// All that a "yes" is to.
private struct StartDetails: View {
    let start: StoppedStart

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: "\(start.agent) would read \(start.files.count == 1 ? "this file" : "these \(start.files.count) files") and could do what \(start.files.count == 1 ? "it says" : "they say").")
                .font(.system(size: 12.5))
            ForEach(Array(start.files.enumerated()), id: \.offset) { _, file in
                Part(file.place) {
                    VStack(alignment: .leading, spacing: 10) { ForEach(Reason.all(of: file.findings)) { ReasonView(reason: $0) } }
                }
            }
            Label(
                "Not sure? Don't start it, and look at \(start.files.count == 1 ? "the file" : "the files") first. If you trust \(start.files.count == 1 ? "it" : "them"), you are not asked again until something in \(start.files.count == 1 ? "it" : "them") changes.",
                systemImage: "lightbulb.fill"
            )
            .labelStyle(AdviceStyle())
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
        .environment(\.layoutDirection, .leftToRight)
    }
}
