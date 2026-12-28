import AppKit
import Testing

extension Trait where Self == ConditionTrait {
    /// How smoothly something moves is looked at by a person on the real display. A busy Mac drops frames, and a test then fails for nothing.
    public static var onlyByEye: Self { .disabled("the smoothness of an animation is checked live, by a person") }
}

/// What is drawn in a window at one moment: the opaque part of it, in screen coordinates.
@MainActor
public struct SurfaceFrame {
    public let top: CGFloat, centre: CGFloat, width: CGFloat, height: CGFloat

    public init?(of panel: NSPanel) {
        guard let view = panel.contentView, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let scale = CGFloat(bitmap.pixelsWide) / view.bounds.width
        func alpha(_ x: Int, _ y: Int) -> CGFloat { bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0 }
        let middle = bitmap.pixelsWide / 2
        guard let top = (0..<bitmap.pixelsHigh).first(where: { alpha(middle, $0) > 0.95 }) else { return nil }
        let row = min(top + Int(12 * scale), bitmap.pixelsHigh - 1)
        let opaque = (0..<bitmap.pixelsWide).filter { alpha($0, row) > 0.95 }
        guard let first = opaque.first, let last = opaque.last else { return nil }
        // The glass is not drawn into a picture, only the black over it, which is half there at the bottom.
        let end = (top..<bitmap.pixelsHigh).last { alpha(middle, $0) > 0.45 } ?? top
        self.top = panel.frame.maxY - CGFloat(top) / scale
        centre = panel.frame.minX + CGFloat(first + last + 1) / 2 / scale
        width = CGFloat(last - first + 1) / scale
        height = CGFloat(end - top + 1) / scale
    }

    /// On its way between closed and open, which are narrower and wider than this.
    public var isBetween: Bool { width > 260 && width < 410 }

    /// Films opening and closing, and films them again when the Mac was too busy to catch either on its way.
    public static func film(
        _ panel: NSPanel, opens: () async throws -> Void, closes: () async throws -> Void
    ) async throws -> (opening: [SurfaceFrame], closing: [SurfaceFrame]) {
        var film: (opening: [SurfaceFrame], closing: [SurfaceFrame]) = ([], [])
        for _ in 0..<5 {
            try await opens()
            film.opening = try await record(panel)
            try await Task.sleep(for: .milliseconds(500))
            try await closes()
            film.closing = try await record(panel)
            try await Task.sleep(for: .milliseconds(700))
            if film.opening.contains(where: \.isBetween), film.closing.contains(where: \.isBetween) { break }
        }
        return film
    }

    /// Whatever is drawn during the next half second or so.
    public static func record(_ panel: NSPanel, count: Int = 40) async throws -> [SurfaceFrame] {
        var frames: [SurfaceFrame] = []
        for _ in 0..<count {
            if let frame = SurfaceFrame(of: panel) { frames.append(frame) }
            try await Task.sleep(for: .milliseconds(12))
        }
        return frames
    }
}
