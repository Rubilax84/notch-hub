import SwiftUI

/// A system button that tells also when the mouse goes down on it and up again, for a `ClickGate`.
public struct GuardedButton: View {
    private let title: String
    private let isProminent: Bool
    private let pressed: () -> Void
    private let pressEnded: () -> Void
    private let click: () -> Void

    public init(_ title: String, isProminent: Bool = false, pressed: @escaping () -> Void, pressEnded: @escaping () -> Void, click: @escaping () -> Void) {
        self.title = title
        self.isProminent = isProminent
        self.pressed = pressed
        self.pressEnded = pressEnded
        self.click = click
    }

    public var body: some View {
        look
            .controlSize(.large)
            .fixedSize()
            .guarded(pressed: pressed, pressEnded: pressEnded)
    }

    @ViewBuilder private var look: some View {
        if isProminent { Button(title, action: click).buttonStyle(.glassProminent) } else { Button(title, action: click).buttonStyle(.glass) }
    }
}

extension View {
    /// Has a button of any look tell when the mouse goes down on it and up again, for a `ClickGate`.
    public func guarded(pressed: @escaping () -> Void, pressEnded: @escaping () -> Void) -> some View {
        modifier(PressReport(pressed: pressed, pressEnded: pressEnded))
    }
}

private struct PressReport: ViewModifier {
    let pressed: () -> Void
    let pressEnded: () -> Void
    @GestureState private var isDown = false

    func body(content: Content) -> some View {
        content.simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .updating($isDown) { _, isDown, _ in
                    if !isDown { pressed() }
                    isDown = true
                }
                // After the button has had its turn.
                .onEnded { _ in Task { pressEnded() } }
        )
    }
}
