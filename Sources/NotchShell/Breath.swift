import Foundation

/// The light along the edge as numbers, for each moment of it: two breaths, while shades of one colour flow from the middle to both sides.
/// They are those of the film that the owner has chosen. It is only drawn elsewhere.
struct Breath: Equatable {
    /// 0 to 1, of the state's colour.
    let hue: Double
    /// Something is to stay after it, so it goes later and gives way to that.
    let leavesEdge: Bool

    /// How far a shade goes from the colour. More, and orange would become green and say the wrong thing.
    static let spread = 0.055
    static let length = 3.7
    /// From here on it goes, and what stays may come.
    var fade: ClosedRange<Double> { leavesEdge ? 2.9...3.7 : 2.5...3.4 }

    /// How bright all of it is, 0 to 1.
    func power(at time: Double) -> Double {
        let start = 0.35, breath = 1.375 // the strip has grown by then
        let swell = time < start + 2 * breath ? pow(sin((time - start) / breath * .pi), 2) : 0
        return Self.ease(start, 0.9, time) * (0.35 + 0.65 * swell) * (1 - Self.ease(fade.lowerBound, fade.upperBound, time))
    }

    /// The colour at one place of the edge, 0 at its beginning and 1 at its end.
    func shade(at place: Double, time: Double) -> (hue: Double, light: Double) {
        let fromMiddle = abs(place - 0.5) * 2
        let flow = sin(2 * .pi * (fromMiddle * 1.1 - time * 0.42)), slow = sin(2 * .pi * (place * 1.7 + time * 0.27) + 1.3)
        let shade = hue + Self.spread * (0.65 * flow + 0.35 * slow) + 1
        return (shade.truncatingRemainder(dividingBy: 1), 0.5 + 0.5 * (0.6 * flow + 0.4 * slow))
    }

    private static func ease(_ from: Double, _ to: Double, _ time: Double) -> Double {
        let share = min(max((time - from) / (to - from), 0), 1)
        return share * share * (3 - 2 * share)
    }
}
