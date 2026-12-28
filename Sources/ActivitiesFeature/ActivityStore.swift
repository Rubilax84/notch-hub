import Activities
import HubKit
import NotchShell
import Observation
import SwiftUI

/// What programs show now, and the ones that the user has not decided about.
@MainActor @Observable
public final class ActivityStore {
    /// A program that came for the first time, with the last thing it wanted to show.
    struct Newcomer: Identifiable {
        let client: Client
        var activity: Activity
        var ends: ContinuousClock.Instant
        nonisolated var id: String { client.id }
    }

    static let mostNewcomers = 3

    private(set) var entries: [ActivityBoard.Entry] = []
    private(set) var newcomers: [Newcomer] = []
    /// Newcomers that were in the hub while it was open.
    private(set) var seenNewcomers: Set<String> = []

    @ObservationIgnored private var board = ActivityBoard()
    @ObservationIgnored private let presses = PressDesk()
    @ObservationIgnored private var steadyFrom: ContinuousClock.Instant?
    @ObservationIgnored private var cleaning: Task<Void, Never>?
    @ObservationIgnored private let door: any ClientDoor
    @ObservationIgnored private let choices: any ClientChoices
    @ObservationIgnored private let now: () -> ContinuousClock.Instant
    @ObservationIgnored private let onChange: () -> Void

    public init(
        door: any ClientDoor, choices: any ClientChoices, now: @escaping () -> ContinuousClock.Instant = { .now }, onChange: @escaping () -> Void
    ) {
        (self.door, self.choices, self.now, self.onChange) = (door, choices, now, onChange)
    }

    /// Until it is cancelled. Then nothing is shown any more, and nobody waits.
    func follow() async {
        await door.serve { [weak self] client, message in await self?.answer(message, of: client) ?? .refused(.notAllowed) }
        cleaning?.cancel()
        board = ActivityBoard()
        newcomers = []
        draw()
    }

    func answer(_ message: ClientMessage, of client: Client) async -> ClientReply {
        guard board.hears(client, at: now()) else { return .refused(.tooOften) }
        switch (message, choices.isAllowed(client)) {
        case (_, false?): return .refused(.notAllowed)
        case (.show(let activity, let lifetime), nil): return meet(client, activity, for: lifetime)
        case (.show(let activity, let lifetime), true?):
            guard board.show(activity, of: client, for: lifetime, at: now()) else { return .refused(.tooMany) }
            draw()
            return .shown
        case (.end(let id), _):
            board.end(id, of: client)
            for index in newcomers.indices where newcomers[index].client == client && newcomers[index].activity.id == id { newcomers[index].ends = now() }
            draw()
            return .ended
        case (.awaitPress(let id), _): return await press(in: ActivityBoard.Entry.ID(client: client.id, activity: id))
        }
    }

    /// A click on a button of a tile. One that lands on what has only just come there is not meant for it.
    func press(_ button: Activity.Button, in id: ActivityBoard.Entry.ID) {
        if let steadyFrom, now() < steadyFrom { return }
        guard let entry = entries.first(where: { $0.id == id }), entry.activity.buttons.contains(button) else { return }
        presses.press(button.id, in: id)
    }

    func decide(_ newcomer: Newcomer, isAllowed: Bool) {
        choices.set(newcomer.client, isAllowed: isAllowed)
        newcomers.removeAll { $0.id == newcomer.id }
        if isAllowed, newcomer.ends > now() { _ = board.show(newcomer.activity, of: newcomer.client, for: newcomer.ends - now(), at: now()) }
        draw()
    }

    /// The settings have changed: whoever may no longer show anything is gone at once.
    public func choicesChanged() {
        for client in Set(board.entries.map(\.client)) where choices.isAllowed(client) != true { board.removeAll(of: client) }
        newcomers.removeAll { choices.isAllowed($0.client) != nil }
        draw()
    }

    func seen() {
        board.markSeen()
        seenNewcomers.formUnion(newcomers.map(\.id))
        draw()
    }

    private func meet(_ client: Client, _ activity: Activity, for lifetime: Duration) -> ClientReply {
        let ends = now() + min(lifetime, ActivityBoard.lifetimes.upperBound)
        if let index = newcomers.firstIndex(where: { $0.client == client }) {
            (newcomers[index].activity, newcomers[index].ends) = (activity, ends)
        } else {
            guard newcomers.count < Self.mostNewcomers else { return .refused(.tooMany) }
            newcomers.append(Newcomer(client: client, activity: activity, ends: ends))
        }
        draw()
        return .asked
    }

    private func press(in id: ActivityBoard.Entry.ID) async -> ClientReply {
        guard isThere(id) else { return .ended }
        return await presses.next(in: id)
    }

    private func isThere(_ id: ActivityBoard.Entry.ID) -> Bool {
        entries.contains { $0.id == id } || newcomers.contains { $0.client.id == id.client && $0.activity.id == id.activity && $0.ends > now() }
    }

    private func draw() {
        board.removeEnded(at: now())
        let latest = board.entries
        if latest != entries {
            if latest.map(\.steadiness) != entries.map(\.steadiness) { steadyFrom = now() + ClickGate<Int>.pause }
            withAnimation(Motion.change) { entries = latest }
        }
        presses.keep(where: isThere)
        scheduleCleaning()
        onChange()
    }

    private func scheduleCleaning() {
        cleaning?.cancel()
        let ends = ([board.nextEnd] + newcomers.map { $0.ends > now() ? $0.ends : nil }).compactMap(\.self).min()
        guard let ends else { return }
        cleaning = Task { [weak self] in
            try? await Task.sleep(until: ends, clock: .continuous)
            if !Task.isCancelled { self?.draw() }
        }
    }
}

private extension ActivityBoard.Entry {
    /// What decides where its buttons stand. A figure that only goes on moves nothing.
    var steadiness: [String] {
        [id.client, id.activity, activity.state.rawValue, "\(activity.progress == nil)", "\(activity.values.isEmpty)"] + activity.buttons.flatMap { [$0.id, $0.title] }
    }
}
