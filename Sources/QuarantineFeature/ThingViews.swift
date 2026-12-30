import HubKit
import HubStyle
import Quarantine
import SwiftUI

struct ThingTitle: View {
    let thing: QuarantinedThing
    /// Under the name. The reason, where it does not stand below anyway.
    let words: String

    var body: some View {
        HStack(spacing: 11) {
            Badge(QuarantineWords.symbol, QuarantinePage.plate, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: thing.name).font(.system(size: 13.5, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                HStack(spacing: 0) {
                    Text(verbatim: words).lineLimit(1)
                    if let moved = thing.moved {
                        TimelineView(.periodic(from: .now, by: 30)) { context in
                            Text(" · \(Date.AnchoredRelativeFormatStyle(anchor: moved, presentation: .numeric, unitsStyle: .abbreviated).format(max(context.date, moved)))")
                        }
                        .fixedSize()
                    }
                }
                .font(.system(size: 11.5))
                .foregroundStyle(.quiet)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// All that a "yes" is to: why it was moved and what that could do, then where it goes back to and every file that will be trusted.
struct ThingDetails: View {
    let thing: QuarantinedThing

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Reason.all(of: thing.findings)) { ReasonView(reason: $0) }
            if thing.timesBefore > 0 {
                Text("It was moved \(thing.timesBefore == 1 ? "once" : "\(thing.timesBefore) times") before. Something on this Mac installs it again.")
                    .font(.system(size: 12))
            }
            Advice("Not sure? Leave it there. It can do nothing in quarantine, and you can put it back later. Put it back only if you installed it yourself and trust whoever made it.")
            Part("Where it was") { Text(verbatim: thing.place).font(.system(size: 11.5, design: .monospaced)) }
            if !thing.files.isEmpty {
                Part("Trusted if you put it back, \(QuarantineWords.files(thing.files.count))") {
                    Text(verbatim: thing.files.joined(separator: "\n")).font(.system(size: 11.5, design: .monospaced))
                }
            }
            if !thing.links.isEmpty {
                Part("Links to other places, not checked") { Text(verbatim: thing.links.joined(separator: "\n")).font(.system(size: 11.5, design: .monospaced)) }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// One thing that is wrong, with every place where it was found.
struct Reason: Identifiable, Equatable {
    let says: String
    let means: String?
    let places: [QuarantinedThing.Finding]
    var id: String { says }

    /// In the order they were found.
    static func all(of findings: [QuarantinedThing.Finding]) -> [Reason] {
        var order: [String] = []
        for finding in findings where !order.contains(finding.says) { order.append(finding.says) }
        return order.map { says in
            let places = findings.filter { $0.says == says }
            return Reason(says: says, means: places.lazy.compactMap(\.means).first, places: places)
        }
    }

    /// As a sentence of its own.
    var title: String { "It " + says }
}

struct ReasonView: View {
    let reason: Reason

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(verbatim: reason.title).font(.system(size: 13, weight: .semibold)).accessibilityAddTraits(.isHeader)
            if let means = reason.means { Text(verbatim: means).font(.system(size: 12.5)) }
            ForEach(Array(reason.places.enumerated()), id: \.offset) { _, finding in
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: finding.place).font(.system(size: 11)).foregroundStyle(.quiet)
                    Text(verbatim: finding.text).font(.system(size: 11.5, design: .monospaced))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                // The line it is all about: it is found before anything is read.
                .background(Palette.yellow.opacity(0.13), in: .rect(cornerRadius: 6))
                .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Palette.yellow.opacity(0.35), lineWidth: 0.75) }
            }
        }
    }
}

/// What to do when one does not know.
struct Advice: View {
    private let words: String
    init(_ words: String) { self.words = words }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: "questionmark.circle.fill").font(.system(size: 12)).foregroundStyle(Palette.sky).accessibilityHidden(true)
            Text(verbatim: words).font(.system(size: 12)).foregroundStyle(.quiet)
        }
    }
}

extension QuarantinedThing.Finding {
    var place: String { line.map { "\(file), line \($0)" } ?? file }
}

struct Part<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.quiet).accessibilityAddTraits(.isHeader)
            content
        }
    }
}

/// What can be done with it, or how that is made possible.
struct ThingActions: View {
    let thing: QuarantinedThing
    let store: QuarantineStore
    let isRead: Bool
    let copy: (String) -> Void
    /// `nil` where it is not asked about.
    var leave: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let hint { Text(verbatim: hint.words).font(.system(size: 11.5)).foregroundStyle(.quiet).fixedSize(horizontal: false, vertical: true) }
            HStack(spacing: 8) {
                if let command = hint?.command { button("Copy Command") { copy(command) } }
                Spacer(minLength: 0)
                if let leave { button("Leave It There", leave) }
                if store.shelf?.puttingBack == .possible, !thing.isTaken {
                    button("Put Back and Trust") { store.putBack(thing) }
                        .disabled(!isRead)
                        .accessibilityHint(isRead ? "" : "Read it to its end first")
                }
            }
            .disabled(store.steps[thing.id] == .sending)
        }
    }

    private var hint: ActionHint? { ActionHint(thing, store.shelf?.puttingBack, store.steps[thing.id]) }

    private func button(_ title: String, _ click: @escaping () -> Void) -> some View {
        GuardedButton(title) { store.pressed(on: thing) } pressEnded: { store.pressEnded() } click: { click() }
    }
}

/// Why there is no button, or what became of the click.
struct ActionHint: Equatable {
    let words: String
    let command: String?

    init?(_ thing: QuarantinedThing, _ puttingBack: PuttingBack?, _ step: QuarantineStore.Step?) {
        let byHand = "envai watch restore \(thing.id)"
        switch (step, puttingBack) {
        case (.sending, _): return nil
        case _ where thing.isTaken: (words, command) = ("Something is there again. Move it away, then this one can go back.", nil)
        case (.failed, _): (words, command) = ("envai did not put it back. In Terminal it says why.", byHand)
        case (nil, .needs(let command)): (words, self.command) = ("To put it back from here, allow Notch Hub once in Terminal.", command)
        case (nil, .impossible), (nil, nil): (words, command) = ("It can be put back in Terminal.", byHand)
        case (nil, .possible): return nil
        }
    }
}
