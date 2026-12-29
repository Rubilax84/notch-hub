import AppKit
import SwiftUI

/// Draws a breath around a shape, once. All of it is handed to the window server at the beginning, and the app has nothing to do while it runs.
final class BreathView: NSView {
    /// One of the three layers that lie over each other: a thin line, a near glow and a far one.
    private struct Band {
        let width: CGFloat, blur: CGFloat, strength: Double, white: Double
        /// A blurred one needs few parts to look like one line.
        let parts: Int

        static let all = [
            Band(width: 16, blur: 16, strength: 0.6, white: 0, parts: 30), Band(width: 6, blur: 5, strength: 0.85, white: 0.1, parts: 45),
            Band(width: 1.6, blur: 0, strength: 1, white: 0.5, parts: 90),
        ]
    }

    /// How far the glow can be seen from the edge.
    static let reach: CGFloat = 48
    /// Colours between which the window server goes over by itself. All of them move slowly.
    private static let shadesASecond = 10.0, powersASecond = 30.0

    private let breath: Breath
    private let shape: NotchShape
    private let form: CGRect

    /// `form` is where the shape stands in this view, counted from below.
    init(_ breath: Breath, around shape: NotchShape, form: CGRect, size: CGSize) {
        (self.breath, self.shape, self.form) = (breath, shape, form)
        super.init(frame: CGRect(origin: .zero, size: size))
        wantsLayer = true
        layerUsesCoreImageFilters = true
    }

    /// Core Animation drops what is to move in a layer that stands in no window.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil, layer?.sublayers == nil { layer?.addSublayer(light()) }
    }

    private func light() -> CALayer {
        let turned = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: form.minX, ty: form.maxY), local = CGRect(origin: .zero, size: form.size)
        let contour = shape.contour(in: local).applying(turned).cgPath
        let light = CALayer()
        light.frame = bounds
        light.opacity = 0
        light.mask = Self.outside(of: shape.path(in: local).applying(turned).cgPath, in: bounds)
        Band.all.map { Self.layer($0, breath, along: contour, in: bounds) }.forEach(light.addSublayer)
        light.add(Self.course("opacity", each: Self.powersASecond) { [breath] in breath.power(at: $0) }, forKey: "power")
        return light
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("not from a file") }

    /// The shape itself stays as it is: the capsule is of glass, and the glow would shine through it.
    private static func outside(of shape: CGPath, in bounds: CGRect) -> CALayer {
        let path = CGMutablePath(), mask = CAShapeLayer()
        path.addRect(bounds)
        path.addPath(shape)
        mask.frame = bounds
        mask.path = path
        mask.fillRule = .evenOdd
        return mask
    }

    private static func layer(_ band: Band, _ breath: Breath, along contour: CGPath, in bounds: CGRect) -> CALayer {
        let layer = CALayer()
        layer.frame = bounds
        if band.blur > 0, let blur = CIFilter(name: "CIGaussianBlur", parameters: [kCIInputRadiusKey: band.blur]) { layer.filters = [blur] }
        for part in 0..<band.parts {
            let count = Double(band.parts), line = CAShapeLayer()
            line.frame = bounds
            line.path = contour
            line.fillColor = nil
            line.lineWidth = band.width
            line.strokeStart = Double(part) / count
            line.strokeEnd = min(1, (Double(part) + 1.15) / count) // or a seam would be seen between two
            line.add(course("strokeColor", each: shadesASecond) { time in
                let shade = breath.shade(at: (Double(part) + 0.5) / count, time: time)
                return NSColor(hue: shade.hue, saturation: 0.88 - band.white * shade.light, brightness: 1, alpha: band.strength * (0.35 + 0.65 * shade.light)).cgColor
            }, forKey: "shade")
            layer.addSublayer(line)
        }
        return layer
    }

    private static func course(_ key: String, each rate: Double, value: (Double) -> Any) -> CAAnimation {
        let course = CAKeyframeAnimation(keyPath: key), steps = Int((Breath.length * rate).rounded(.up))
        course.values = (0...steps).map { value(Double($0) / Double(steps) * Breath.length) }
        course.duration = Breath.length
        return course
    }
}
