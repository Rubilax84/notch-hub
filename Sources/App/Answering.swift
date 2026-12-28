import Observation

/// Whether the user answers requests from the notch.
@MainActor @Observable
final class Answering {
    /// It was wanted and could not start.
    let hasFailed: Bool
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let gate: AnsweringGate

    init(_ preferences: Preferences, gate: AnsweringGate, hasFailed: Bool) {
        self.preferences = preferences
        self.gate = gate
        self.hasFailed = hasFailed
        gate.set(.wanted, preferences.answers)
    }

    var isOn: Bool { preferences.answers }

    func turn(on: Bool) {
        preferences.answers = on
        gate.set(.wanted, on)
    }
}
