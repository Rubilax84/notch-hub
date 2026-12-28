import SwiftUI

/// A system button that tells also when the mouse goes down on it and up again, for a `ClickGate`.
public struct GuardedButton: View {
    private let title: String
    private let pressed: () -> Void
    private let pressEnded: () -> Void
    private let click: () -> Void
    @GestureState private var isDown = false

    public init(_ title: String, pressed: @escaping () -> Void, pressEnded: @escaping () -> Void, click: @escaping () -> Void) {
        self.title = title
        self.pressed = pressed
        self.pressEnded = pressEnded
        self.click = click
    }

    public var body: some View {
        Button(title, action: click)
            .buttonStyle(.glass)
            .controlSize(.large)
            .fixedSize()
            .simultaneousGesture(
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
