import Foundation
import HubKit
import NotchShell
import Observation
import Quarantine
import SwiftUI

/// The start that waits for the user, and the way of their answer back.
@MainActor @Observable
public final class StartStore {
    private(set) var start: StoppedStart?

    @ObservationIgnored private var gate = ClickGate<StoppedStart.ID>()
    @ObservationIgnored private let keeper: any StartKeeper
    @ObservationIgnored private let now: () -> ContinuousClock.Instant
    @ObservationIgnored private let onChange: () -> Void

    public convenience init(keeper: any StartKeeper, onChange: @escaping () -> Void) {
        self.init(keeper: keeper, now: { .now }, onChange: onChange)
    }

    init(keeper: any StartKeeper, now: @escaping () -> ContinuousClock.Instant, onChange: @escaping () -> Void) {
        self.keeper = keeper
        self.now = now
        self.onChange = onChange
    }

    /// Works until it is cancelled.
    public func follow() async {
        for await event in keeper.starts() {
            switch event {
            case .asks(let start): show(start)
            case .over(let id): if start?.id == id { show(nil) }
            }
        }
        show(nil)
    }

    // MARK: What the view reports

    func moved() { gate.changed(at: now()) }
    func pressed(on start: StoppedStart) { gate.pressed(on: start.id, at: now()) }
    func pressEnded() { gate.pressEnded() }

    func answer(_ start: StoppedStart, isTrusted: Bool) {
        guard gate.takesClick(on: start.id, at: now()), self.start?.id == start.id else { return }
        show(nil)
        Task { await keeper.answer(start.id, isTrusted: isTrusted) }
    }

    private func show(_ start: StoppedStart?) {
        gate.changed(at: now())
        withAnimation(Motion.change) { self.start = start }
        onChange()
    }
}
