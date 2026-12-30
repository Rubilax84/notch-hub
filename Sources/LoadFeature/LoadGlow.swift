import HubStyle
import LoadCore
import SwiftUI

/// The level of work that has lasted, for the light around the closed notch.
@MainActor
final class WorkLevel {
    private(set) var level = LoadLevel.usual
    private var gauge = LevelGauge()
    private let now: () -> LevelGauge.Instant
    private let onChange: () -> Void

    init(now: @escaping () -> LevelGauge.Instant = { .now }, onChange: @escaping () -> Void) { (self.now, self.onChange) = (now, onChange) }

    func take(_ use: Double) {
        gauge.take(use, at: now())
        guard gauge.level != level else { return }
        level = gauge.level
        onChange()
    }
}

extension LoadLevel {
    /// Around the closed notch. No orange: there it says that somebody waits for the user.
    var glow: Color? {
        switch self {
        case .usual: nil
        case .raised, .high: Palette.yellow
        case .extreme: Palette.red
        }
    }

    /// Of a ring in the open hub, where it is plain what is meant. `nil` leaves the ring its own.
    var ring: [Color]? {
        switch self {
        case .usual: nil
        case .raised: [Palette.yellow]
        case .high: [Palette.orange]
        case .extreme: [Palette.red]
        }
    }

    /// The colour in a word.
    var spoken: String? {
        switch self {
        case .usual: nil
        case .raised: "raised"
        case .high: "high"
        case .extreme: "very high"
        }
    }
}

extension Strain {
    var level: LoadLevel {
        switch self {
        case .heat, .memoryOut: .extreme
        case .memory, .work: .raised
        }
    }
}
