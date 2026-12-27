import SwiftUI

extension View {
    /// For a figure: digits of one width, and the new one simply stands there. A figure that moves draws the eye each time
    /// it changes, and most of them change each second. Gauges and the wave stand still for the same reason, and because
    /// half a second of movement each second takes half a core.
    public func figure() -> some View { monospacedDigit().contentTransition(.identity) }
}
