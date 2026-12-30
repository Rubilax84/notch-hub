import Foundation

/// The light along the edge as numbers, for each moment of it: two breaths, while shades of one colour flow from the middle to both sides.
/// The owner has chosen it on the real notch. It is only drawn elsewhere.
struct Breath: Equatable {
    /// 0 to 1, of the state's colour.
    let hue: Double
    /// Something lasts, so the second breath goes over into a calm glow. Else it goes out.
    let staysLit: Bool

    /// How far a shade goes from the colour. More, and orange would become green and say the wrong thing.
    static let spread = 0.055
    /// The strip has grown by the first moment. Between two moments the power goes over without a corner.
    private static let start = 0.3, firstTop = 1.25, between = 2.2, secondTop = 3.15
    static let length = 4.75
    /// Of the calm glow at its brightest. It lies over what is beside the notch for as long as somebody waits.
    static let calmPower = 0.6
    /// How far it draws back with each of its own breaths, and how long one of them takes: that of a person at rest.
    static let calmDepth = 0.32, calmLength = 5.0
    /// From here on the light goes over into what stays.
    static let fade = secondTop

    /// How bright all of it is, 0 to 1.
    func power(at time: Double) -> Double {
        switch time {
        case ..<Self.firstTop: Self.ease(Self.start, Self.firstTop, time)
        case ..<Self.between: 1 - 0.5 * Self.ease(Self.firstTop, Self.between, time)
        case ..<Self.secondTop: 0.5 + 0.5 * Self.ease(Self.between, Self.secondTop, time)
        default: 1 - (staysLit ? 1 - Self.calmPower : 1) * Self.ease(Self.secondTop, Self.length, time)
        }
    }

    /// How bright what stays is. It begins and ends each breath at its brightest and without a corner, so it goes on from where the light has settled.
    static func calmPower(at time: Double) -> Double { calmPower - calmDepth * (1 - cos(2 * .pi * time / calmLength)) / 2 }

    /// The colour at one place of the edge, 0 at its beginning and 1 at its end. In the calm glow it is the same everywhere.
    func shade(at place: Double, time: Double) -> (hue: Double, light: Double) {
        let fromMiddle = abs(place - 0.5) * 2, life = staysLit ? 1 - Self.ease(Self.secondTop, Self.length, time) : 1
        let flow = sin(2 * .pi * (fromMiddle * 1.1 - time * 0.3)), slow = sin(2 * .pi * (place * 1.7 + time * 0.2) + 1.3)
        let shade = hue + life * Self.spread * (0.65 * flow + 0.35 * slow) + 1
        return (shade.truncatingRemainder(dividingBy: 1), 0.5 + 0.5 * (life * (0.6 * flow + 0.4 * slow) + (1 - life) * 0.6))
    }

    private static func ease(_ from: Double, _ to: Double, _ time: Double) -> Double {
        let share = min(max((time - from) / (to - from), 0), 1)
        return share * share * (3 - 2 * share)
    }
}
