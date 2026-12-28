import AppKit
@testable import NotchShell
import SwiftUI
import Testing

@MainActor struct SurfaceBackgroundTests {
    /// What the processor paints it paints anew for each frame while the surface grows, and the frame waits for it.
    @Test(arguments: [true, false], [0, 38] as [CGFloat])
    func nothingInItIsPaintedByTheProcessor(isOpen: Bool, housing: CGFloat) {
        let shape = NotchShape(flare: housing > 0 ? 10 : 0, bottomRadius: 16, roundsTop: housing == 0)
        let hosting = NSHostingView(rootView: SurfaceBackground(shape: shape, isOpen: isOpen, housingHeight: housing).frame(width: 300, height: 200))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 400, height: 300), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        hosting.displayIfNeeded()
        CATransaction.flush()
        let all = hosting.layer.map(layers) ?? []
        #expect(all.count > 5)
        #expect(all.filter { $0.contents != nil && $0.bounds.width > 100 }.map { "\(type(of: $0)) \($0.bounds.size)" } == [])
    }

    private func layers(in layer: CALayer) -> [CALayer] {
        [layer] + (layer.mask.map(layers) ?? []) + (layer.sublayers ?? []).flatMap(layers)
    }
}
