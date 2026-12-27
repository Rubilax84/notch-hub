import LoadCore
import NotchShell
import Observation
import SwiftUI

/// Whether the Mac chokes, known while the hub is closed.
@MainActor @Observable
final class StrainStore {
    private(set) var shown: Strain?
    @ObservationIgnored private var gauge = StrainGauge()
    @ObservationIgnored private let source: any StrainSource
    @ObservationIgnored private let now: () -> StrainGauge.Instant
    @ObservationIgnored private let sleep: (Duration) async -> Void
    @ObservationIgnored private let onChange: () -> Void

    init(
        _ source: some StrainSource, now: @escaping () -> StrainGauge.Instant = { .now },
        sleep: @escaping (Duration) async -> Void = { try? await Task.sleep(for: $0, clock: .suspending) }, onChange: @escaping () -> Void
    ) {
        self.source = source
        self.now = now
        self.sleep = sleep
        self.onChange = onChange
    }

    /// Until it is cancelled or the source has nothing more to say.
    func follow() async {
        var waiting: Task<Void, Never>?
        for await signs in source.signs() {
            gauge.take(signs.strains, at: now())
            tell()
            waiting?.cancel()
            waiting = gauge.due.map { due in
                Task {
                    await sleep(due - now())
                    guard !Task.isCancelled else { return }
                    gauge.look(at: now())
                    tell()
                }
            }
        }
        waiting?.cancel()
    }

    private func tell() {
        guard shown != gauge.shown else { return }
        withAnimation(Motion.change) { shown = gauge.shown }
        onChange()
    }
}
