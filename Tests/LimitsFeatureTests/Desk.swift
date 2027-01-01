import AppKit
import Foundation
import HubKit
@testable import Limits
@testable import LimitsFeature
@testable import NotchShell
import SwiftUI
import Synchronization

/// Agents that say what a test wants, when it wants it.
final class FakeAgents: LimitSource {
    private struct State { var isHere = true, asked = 0, answers: [[LimitReading]] = [[]], hasNone = false, failing: [LimitOwner] = [], heldFrom = Int.max }
    private let state = Mutex(State())

    var asked: Int { state.withLock { $0.asked } }
    /// Each of the answers belongs to a program of its own. An empty one could not find out.
    func say(_ answers: [LimitReading]...) { state.withLock { ($0.answers, $0.hasNone) = (answers, false) } }
    /// These are asked as well, and cannot find out.
    func fail(_ owners: LimitOwner...) { state.withLock { $0.failing = owners } }
    /// An empty answer is one of somebody without limits from here on.
    func haveNone() { state.withLock { $0.hasNone = true } }
    /// Has the programs from this one on wait with their answers.
    func hold(_ isHeld: Bool, from index: Int = 0) { state.withLock { $0.heldFrom = isHeld ? index : .max } }
    func leave() { state.withLock { $0.isHere = false } }

    func questions() -> [LimitQuestion] {
        guard state.withLock({ $0.isHere }) else { return [] }
        return state.withLock { $0.answers }.enumerated().map { index, answer in
            LimitQuestion(of: answer.first?.owner ?? LimitOwner(agent: "Agent \(index)")) { [self] in
                state.withLock { if index == 0 { $0.asked += 1 } }
                while state.withLock({ $0.heldFrom <= index }), !Task.isCancelled { try? await Task.sleep(for: .milliseconds(1)) }
                return answer.isEmpty && !state.withLock({ $0.hasNone }) ? .silent : .told(answer)
            }
        } + state.withLock { $0.failing }.map { LimitQuestion(of: $0) { .silent } }
    }
}

/// The module with its time in a test's hand.
@MainActor
final class Desk {
    /// Waits that end when the test says so, as at the waking of the Mac.
    private final class Waits: Sendable {
        private typealias Waiter = (time: TimeInterval, continuation: CheckedContinuation<Void, any Error>)
        private let state = Mutex((asked: [TimeInterval](), standing: [UUID: Waiter]()))
        var asked: [TimeInterval] { state.withLock { $0.asked } }
        var standing: [TimeInterval] { state.withLock { $0.standing.values.map(\.time) } }

        func end() {
            let all = state.withLock { state in defer { state.standing = [:] }; return Array(state.standing.values) }
            all.forEach { $0.continuation.resume() }
        }

        func wait(_ time: TimeInterval) async throws {
            let id = UUID()
            state.withLock { $0.asked.append(time) }
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    let isGivenUp = state.withLock { state in
                        if Task.isCancelled { return true }
                        state.standing[id] = (time, continuation)
                        return false
                    }
                    if isGivenUp { continuation.resume(throwing: CancellationError()) }
                }
            } onCancel: {
                state.withLock { $0.standing.removeValue(forKey: id) }?.continuation.resume(throwing: CancellationError())
            }
        }
    }

    static let start = Date(timeIntervalSince1970: 1_798_391_700) // 2026-12-27 17:15 UTC, a Sunday
    let agents = FakeAgents()
    let changes = ModuleChanges()
    var now = Desk.start
    private(set) var told = 0
    private let waits = Waits()
    private var running: Task<Void, Never>?
    /// It may outlive the test for a moment, while the hub that runs it is taken down.
    private(set) lazy var store = LimitsStore(
        survey: LimitSurvey([agents]), now: { [weak self] in self?.now ?? Desk.start }, wait: { [waits] in try await waits.wait($0) }
    ) { [weak self, changes] in
        self?.told += 1
        changes.tell()
    }
    private(set) lazy var module = HubModule.limits(store, changes: changes)

    /// All that were ever begun, also by a task that had been given up before it ran.
    var waited: [TimeInterval] { waits.asked }
    /// Those under way.
    var waiting: [TimeInterval] { waits.standing }
    func endWait() { waits.end() }

    /// The hub of the app with this module alone in it, on displays far away from the real ones: 9 has a notch.
    func shell(isContrast: Bool = false) -> NotchShell<AnyView> {
        let hub = ModuleHub([module])
        let screens = [
            Screen(id: 9, frame: CGRect(x: -20000, y: -20000, width: 1512, height: 982), camera: .notch(CGRect(x: -19336.5, y: -19050, width: 185, height: 32))),
            Screen(id: 10, frame: CGRect(x: -17000, y: -20000, width: 1920, height: 1080)),
        ]
        let shell = NotchShell(
            signal: hub.signal, surroundings: Surroundings(screens: { screens }, pointer: { CGPoint(x: -19244, y: -19500) }, announce: { _ in }), onOpen: { hub.opened() }, onClose: { hub.seen() }
        ) { page, dismiss in
            AnyView(HubView(hub: hub, page: page, dismiss: dismiss).environment(\._colorSchemeContrast, isContrast ? .increased : .standard))
        }
        shell.arrange()
        hub.start { shell.show($0) }
        return shell
    }

    func run() { running = Task { await store.follow() } }
    func stop() async {
        running?.cancel()
        await running?.value
    }

    static func window(_ percent: Double, _ minutes: Int = 300, in hours: Double? = 2, models: String? = nil) -> LimitWindow {
        LimitWindow(minutes: minutes, models: models, percent: percent, resets: hours.map { start + $0 * 3600 })!
    }

    static func reading(_ agent: String, _ profile: String?, _ windows: LimitWindow..., ago minutes: Double? = 0) -> LimitReading {
        LimitReading(owner: LimitOwner(agent: agent, profile: profile), windows: windows, asOf: minutes.map { start - $0 * 60 })
    }

    static func warning(_ reading: LimitReading) -> LimitWarning { LimitWarning(owner: reading.owner, window: reading.windows[0]) }
    static func line(_ reading: LimitReading) -> LimitLine { LimitLine(owner: reading.owner, windows: reading.windows, asOf: reading.asOf)! }
}
