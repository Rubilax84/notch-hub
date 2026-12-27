import AppKit
@testable import NotchShell
import SwiftUI
import Testing

/// Pictures to look at, not a check: NOTCH_PICTURES=<folder> swift test --filter Pictures
/// The top of a display with the hub in it. The camera and the menu bar are drawn here, and the glass cannot be seen.
@MainActor @Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["NOTCH_PICTURES"] != nil))
struct DisplayPictures {
    @Test(arguments: [
        Report(name: "111x20", size: CGSize(width: 1024, height: 663), gap: CGSize(width: 111, height: 20)),
        Report(name: "156x28", size: CGSize(width: 1440, height: 932), gap: CGSize(width: 156, height: 28)),
        Report(name: "185x32", size: CGSize(width: 1512, height: 982), gap: CGSize(width: 185, height: 32)),
        Report(name: "185x33.5", size: CGSize(width: 1710, height: 1107), gap: CGSize(width: 185, height: 33.5), shift: 0.5),
        Report(name: "220x38", size: CGSize(width: 1800, height: 1169), gap: CGSize(width: 220, height: 38)),
        Report(name: "island", size: CGSize(width: 1512, height: 993), gap: CGSize(width: 59, height: 40), menuBar: 45),
        Report(name: "external", size: CGSize(width: 1920, height: 1080), menuBar: 30),
    ])
    func displays(report: Report) async throws {
        let signal = HubSignal(state: .waiting, count: 12, label: "")
        let place = try #require(PlacementPolicy.place(on: [report.screen], signal: signal, pointer: .zero, current: nil).surfaces[9])
        let surface = SurfaceController(screen: report.screen, surface: place, signal: signal, title: "Sessions", onChange: { _, _ in }) { _, _ in
            Text("What the feature shows").frame(maxWidth: .infinity, minHeight: 90)
        }
        defer { surface.remove() }
        try await draw("closed", report, surface)
        var asking = signal
        asking.attention = Attention(id: UUID(), title: "Permission", detail: "12 of 12")
        surface.update(screen: report.screen, surface: place, signal: asking)
        surface.handle(.called)
        try await draw("open", report, surface)
    }

    private func draw(_ name: String, _ report: Report, _ surface: SurfaceController) async throws {
        try await Task.sleep(for: .milliseconds(900))
        let folder = URL(filePath: ProcessInfo.processInfo.environment["NOTCH_PICTURES"]!)
        let panel = try #require(surface.panel), hub = try Drawing(panel).bitmap
        let size = CGSize(width: 540, height: 190), zoom: CGFloat = 3
        let picture = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * zoom), pixelsHigh: Int(size.height * zoom), bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        picture.size = size
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: picture)
        // The part of the display that is drawn: its middle, from the upper edge down.
        let origin = CGPoint(x: report.frame.midX - size.width / 2, y: report.frame.maxY - size.height)
        func here(_ frame: CGRect) -> CGRect { frame.offsetBy(dx: -origin.x, dy: -origin.y) }
        NSColor(red: 0.42, green: 0.55, blue: 0.72, alpha: 1).setFill()
        CGRect(origin: .zero, size: size).fill()
        let menuBar = max(report.menuBar, report.gap.height)
        NSColor.white.withAlphaComponent(0.25).setFill()
        CGRect(x: 0, y: size.height - menuBar, width: size.width, height: menuBar).fill(using: .sourceOver)
        hub.draw(in: here(panel.frame), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.none.rawValue])
        if case .island = report.camera {
            NSColor.black.setFill()
            NSBezierPath(roundedRect: here(CGRect(x: report.hole.midX - 30, y: report.hole.midY - 16.5, width: 60, height: 33)), xRadius: 16.5, yRadius: 16.5).fill()
        } else if report.camera != nil {
            // The housing in grey over the black, to see that both have the same edges.
            NSColor(white: 0.25, alpha: 1).setFill()
            NotchShape(flare: 0, bottomRadius: report.gap.height * 9 / 32, roundsTop: false).path(in: CGRect(origin: .zero, size: report.gap)).nsPath(in: here(report.hole)).fill()
        }
        try picture.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "display-\(report.name)-\(name).png"))
    }
}

private extension Path {
    /// Turned over: SwiftUI counts downwards, a bitmap upwards.
    func nsPath(in frame: CGRect) -> NSBezierPath {
        NSBezierPath(cgPath: applying(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: frame.minX, ty: frame.maxY)).cgPath)
    }
}
