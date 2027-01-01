import SwiftUI

/// The light around the surfaces, the same on every display.
@MainActor
struct HubLights {
    /// Without it nothing is drawn around the surfaces: they say it in words and symbols alone.
    var isOn = true
    let isStill: () -> Bool

    /// What the surfaces are told: with no light, nothing of what it would be for.
    func shown(_ signal: HubSignal) -> HubSignal {
        var shown = signal
        if !isOn { (shown.happenings, shown.glow) = ([], nil) }
        return shown
    }

    /// One light for all that is new, on every display. Whoever has the hub open sees it there. What came while there was no light is not made up for later.
    func shine(for news: Novelty.News, on surfaces: some Collection<SurfaceController>) {
        guard isOn, let new = news.toShow else { return }
        surfaces.forEach { $0.shine(for: new, isStill: isStill()) }
    }

    /// What lasts, on every display while the user has the hub open on none: there is nothing to call them for.
    func glow(on surfaces: some Collection<SurfaceController>) {
        if !surfaces.contains(where: { $0.model.mode.isOpen }) { surfaces.forEach { $0.glow(isStill: isStill()) } }
    }

    func end(on surfaces: some Collection<SurfaceController>) { surfaces.forEach { $0.light.end() } }
}
