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
    private var pages = OpenPages()

    @ObservationIgnored private let modules: [HubModule]
    @ObservationIgnored private var onSignal: (HubSignal) -> Void = { _ in }
    @ObservationIgnored public private(set) var signal = HubSignal(title: ModuleHub.name)

    public init(_ modules: [HubModule]) {
        precondition(Set(modules.map(\.id)).count == modules.count, "two modules with one id")
        self.modules = modules
        for module in modules { module.changes.listener = { [weak self] in self?.refresh() } }
        refresh()
    }

    /// `onSignal` is called with every change, before the change is drawn.
    public func start(onSignal: @escaping (HubSignal) -> Void) {
        self.onSignal = onSignal
        onSignal(signal)
        for module in modules { Task { await module.run() } }
    }

    /// The overview has been looked at and is closed again.
    public func seen() { shown.forEach { $0.section?.seen() } }

    /// The module whose page is open there, `nil` for the overview.
    func page(in visit: HubVisit) -> HubModule? {
        pages[visit].flatMap { id in modules.first { $0.id == id } }
    }

    func open(_ module: HubModule, in visit: HubVisit) { withAnimation(Motion.change) { pages.open(module.id, in: visit) } }
    func goBack(in visit: HubVisit) { withAnimation(Motion.change) { pages.close(in: visit) } }

    /// Those with a tile in the overview.
    private var shown: [HubModule] {
        let ids = Set(tiles.map(\.module.id))
        return modules.filter { ids.contains($0.id) }
    }

    private func refresh() {
        let voices = modules.map { Voice(glance: $0.glance(), attention: $0.attention?.current()) }
        let front = Arbiter.attending(voices, current: attending.flatMap { now in modules.firstIndex { $0.id == now.id } })
        if let front, modules[front].id != attending?.id { attending = modules[front] }

        let filled = modules.flatMap { module in module.section?.tiles().map { HubTile(module: module, tile: $0) } ?? [] }
        withAnimation(Motion.change) { // a tile that grows or goes moves all below it
            tiles = filled
            pages.keep(Set(filled.map(\.module.id)))
        }

        let next = HubSignal(title: Self.name, glance: Arbiter.glance(voices), attention: front.flatMap { voices[$0].attention })
        guard next != signal else { return }
        signal = next
        onSignal(next)
    }
}

/// A tile and whose it is.
@MainActor
struct HubTile: Identifiable {
    struct ID: Hashable {
        let module: HubModule.ID
        let tile: String
    }

    let module: HubModule
    let tile: ModuleTile
    nonisolated let id: ID

    init(module: HubModule, tile: ModuleTile) {
        self.module = module
        self.tile = tile
        id = ID(module: module.id, tile: tile.id)
    }

    /// Where there is no page, nothing leads to one.
    var opensPage: Bool { tile.opensPage && module.section?.page != nil }
}

/// What one module has to say at the moment.
struct Voice {
    var glance: Glance?
    var attention: Attention?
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
