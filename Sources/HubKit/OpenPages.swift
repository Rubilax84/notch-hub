import CoreGraphics
import NotchShell

/// Which module's page is open on which display. A display without one shows the overview.
///
/// It holds for one visit: whoever opens the hub again begins with the overview. The page is not taken away at the closing,
/// for it is still seen then.
struct OpenPages: Equatable {
    private var pages: [CGDirectDisplayID: Page] = [:]

    private struct Page: Equatable {
        let visit: HubVisit
        let module: HubModule.ID
    }

    subscript(_ visit: HubVisit) -> HubModule.ID? { pages[visit.display].flatMap { $0.visit == visit ? $0.module : nil } }

    mutating func open(_ module: HubModule.ID, in visit: HubVisit) { pages[visit.display] = Page(visit: visit, module: module) }
    mutating func close(in visit: HubVisit) { pages[visit.display] = nil }
    /// Closes the pages of all others.
    mutating func keep(_ modules: Set<HubModule.ID>) { pages = pages.filter { modules.contains($0.value.module) } }
}
