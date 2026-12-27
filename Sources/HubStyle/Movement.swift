import SwiftUI

/// How figures and gauges move from one value to the next: all alike, and not at all with Reduce Motion.
private struct Moving<Value: Equatable>: ViewModifier {
    let value: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View { content.animation(reduceMotion ? nil : .smooth(duration: 0.4), value: value) }
}

extension View {
    /// For a gauge: its length goes over into the next.
    func glides(with value: some Equatable) -> some View { modifier(Moving(value: value)) }

    /// For a figure: digits of one width, and only those that change roll over.
    public func rolls(with value: some Equatable) -> some View {
        monospacedDigit().contentTransition(.numericText()).modifier(Moving(value: value))
    }
}
