import NotchShell
import Observation
import SwiftUI

/// Runs the modules and makes one hub of them. Their order is the order they are shown in.
@MainActor @Observable
public final class ModuleHub {
    static let name = "Notch Hub"

    /// What the overview shows, in order.
    private(set) var tiles: [HubTile] = []
    /// Whose attention page is shown, or was last: the page is still seen while the hub closes.
    private(set) var attending: HubModule?
    /// The user has put away something that is still there.
    public private(set) var hasClosed = false
    private var pages = OpenPages()

    @ObservationIgnored private var modules: [HubModule] = []
    /// What runs, and what was told to end and may not have yet.
    @ObservationIgnored private var runs: [HubModule.ID: Task<Void, Never>] = [:]
    @ObservationIgnored private var moments = Moments()
    @ObservationIgnored private var momentEnds: Task<Void, Never>?
    @ObservationIgnored private var hasStarted = false
    @ObservationIgnored private var onSignal: (HubSignal) -> Void = { _ in }
    @ObservationIgnored public private(set) var signal = HubSignal(title: ModuleHub.name)

    public init(_ modules: [HubModule]) { set(modules) }

    /// From now on these are the modules of the hub, in this order. One that was there already goes on undisturbed. One that is not among them
    /// any more is ended, and nothing of it is shown.
    public func set(_ next: [HubModule]) {
        precondition(Set(next.map(\.id)).count == next.count, "two modules with one id")
        let old = Set(modules.map(\.instance)), kept = Set(next.map(\.instance))
        for module in modules where !kept.contains(module.instance) { runs[module.id]?.cancel() }
        modules = next
        for module in next where !old.contains(module.instance) {
            module.changes.listener = { [weak self] in self?.refresh() }
            if hasStarted { run(module) }
        }
        refresh()
    }

    /// The one before it with this id lets go first of all it holds: both may want the same.
    private func run(_ module: HubModule) {
        runs[module.id] = Task { [before = runs[module.id]] in
            await before?.value
            if !Task.isCancelled { await module.run() }
        }
    }

    /// `onSignal` is called with every change, before the change is drawn.
    public func start(onSignal: @escaping (HubSignal) -> Void) {
        self.onSignal = onSignal
        onSignal(signal)
        hasStarted = true
        modules.forEach(run)
    }

    /// The overview is open now.
    public func opened() { modules.forEach { $0.opened() } }

    /// The overview has been looked at and is closed again.
    public func seen() { shown.forEach { $0.section?.seen() } }

    /// Whatever the user has put away is told again, of every module.
    public func showClosed() { modules.forEach { $0.section?.closed?.show() } }

    /// The module whose page is open there, `nil` for the overview.
    func page(in visit: HubVisit) -> HubModule? {
        pages[visit].flatMap { id in modules.first { $0.id == id } }
    }

    func open(_ module: HubModule, in visit: HubVisit) {
        guard shown.contains(where: { $0.instance == module.instance }) else { return } // a click on a tile that is just going away
        withAnimation(Motion.change) { pages.open(module.id, in: visit) }
    }

    /// The words of the closed notch were clicked. Tells whether that has opened something outside of the hub; else the module's page is open in this visit.
    public func followNote(_ id: String, in visit: HubVisit) -> Bool {
        guard let module = modules.first(where: { $0.glance()?.notes.contains(id) == true }) else { return false } // it was just over
        if module.openNote(id) { return true }
        if module.section?.page != nil { open(module, in: visit) }
        return false
    }

    func goBack(in visit: HubVisit) { withAnimation(Motion.change) { pages.close(in: visit) } }

    /// Those with a tile in the overview.
    private var shown: [HubModule] {
        let ids = Set(tiles.map(\.module.id))
        return modules.filter { ids.contains($0.id) }
    }

    private func refresh() {
        let voices = modules.map { Voice(glance: $0.glance(), attention: $0.attention?.current()) }
        let front = Arbiter.attending(voices, current: attending.flatMap { now in modules.firstIndex { $0.instance == now.instance } })
        if let front, modules[front].instance != attending?.instance { attending = modules[front] }

        let filled = zip(modules, voices).flatMap { module, voice in
            (module.section?.tiles() ?? []).map { HubTile(module: module, tile: $0, alarm: $0.width == .full && $0.isCalledFor ? voice.alarm : nil) }
        }
        withAnimation(Motion.change) { // a tile that grows or goes moves all below it
            // Who waits for the user comes first, then what is wrong. Of the rest the figures that are always there stand above what comes and goes.
            let rest = filled.filter { $0.alarm == nil }
            tiles = [.waiting, .warning].flatMap { alarm in filled.filter { $0.alarm == alarm } } + rest.filter { $0.tile.width == .half } + rest.filter { $0.tile.width == .full }
            pages.keep(Set(tiles.map(\.module.id)))
        }

        hasClosed = modules.contains { $0.section?.closed?.areThere() == true }

        let next = HubSignal(title: Self.name, glance: glance(voices), happenings: modules.flatMap(\.ownHappenings), glow: modules.lazy.compactMap { $0.glow() }.first, attention: front.flatMap { modules[$0].own(voices[$0].attention) })
        guard next != signal else { return }
        signal = next
        onSignal(next)
    }

    private func glance(_ voices: [Voice]) -> Glance? {
        let glance = moments.glance(zip(modules, voices).map { ($0.instance, $1) }, at: .now)
        momentEnds?.cancel()
        momentEnds = moments.ends.map { ends in
            Task { [weak self] in
                try? await Task.sleep(until: ends, clock: .continuous)
                if !Task.isCancelled { self?.refresh() }
            }
        }
        return glance
    }
}

private extension HubModule {
    /// Two modules may call something the same.
    var ownHappenings: [Happening] {
        happenings().map { happening in
            var own = happening
            own.what = self.own(happening.what)
            own.spoken?.subject = happening.spoken?.subject.map(self.own)
            return own
        }
    }

    func own(_ attention: Attention?) -> Attention? {
        var own = attention
        own?.spoken?.subject = attention?.spoken?.subject.map(self.own)
        return own
    }

    private func own(_ name: String) -> String { "\(id.value) \(name)" }
}

/// A tile and whose it is.
@MainActor
struct HubTile: Identifiable {
    struct ID: Hashable {
        let module: ObjectIdentifier
        let tile: String
    }

    let module: HubModule
    let tile: ModuleTile
    /// Something should be done about it: how urgent that is.
    let alarm: Glance.Urgency?
    nonisolated let id: ID

    init(module: HubModule, tile: ModuleTile, alarm: Glance.Urgency?) {
        self.module = module
        self.tile = tile
        self.alarm = alarm
        id = ID(module: module.instance, tile: tile.id)
    }

    /// Where there is no page, nothing leads to one.
    var opensPage: Bool { tile.opensPage && module.section?.page != nil }
}

/// What one module has to say at the moment.
struct Voice {
    var glance: Glance?
    var attention: Attention?

    /// Its urgency, if it is one that something should be done about.
    var alarm: Glance.Urgency? { glance.flatMap { $0.urgency >= .warning ? $0.urgency : nil } }
}

/// Who is heard when several speak at once. There is one place beside the camera and one page to open.
enum Arbiter {
    /// The most urgent; among equals the first in order.
    static func glance(_ voices: [Voice]) -> Glance? {
        voices.compactMap(\.glance).reduce(nil) { best, next in
            guard let best else { return next }
            return next.urgency > best.urgency ? next : best
        }
    }

    /// The one that is shown stays until it is over, so that nothing changes under the user's hand. Then the first in order.
    static func attending(_ voices: [Voice], current: Int?) -> Int? {
        if let current, voices[current].attention != nil { return current }
        return voices.firstIndex { $0.attention != nil }
    }
}

extension MenuCommand {
    /// The way back to what was put away by mistake, or for too long. What comes back is seen at once, in the open hub.
    public static func showClosed(of hub: ModuleHub) -> MenuCommand {
        MenuCommand("Show Closed Items", staysOpen: true, isThere: { hub.hasClosed }) { hub.showClosed() }
    }
}
