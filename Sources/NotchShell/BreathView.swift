import AppKit
import SwiftUI

/// Draws a breath around a shape, once, or only the calm glow at its end, which may go on breathing. Each is handed to the window server in one
/// piece, and the app has nothing to do while it runs.
final class BreathView: NSView {
    /// One of the three layers that lie over each other: a bright line, a near glow and a far one.
    private struct Band {
        let width: CGFloat, blur: CGFloat, white: Double
        /// A blurred one needs few parts to look like one line.
        let parts: Int
        /// The lower, the less it fades as the light grows weak. So the light draws back to the edge and does not turn grey over a coloured wallpaper.
        let fading: Double

        static let all = [
            Band(width: 60, blur: 26, white: 0, parts: 30, fading: 1), Band(width: 20, blur: 9, white: 0.05, parts: 45, fading: 0.6),
            Band(width: 5, blur: 1.5, white: 0.4, parts: 90, fading: 0.4),
        ]
    }

    /// How far the glow can be seen from the edge.
    static let reach: CGFloat = 100
    /// Values between which the window server goes over by itself.
    private static let shadesASecond = 15.0, powersASecond = 60.0
    /// The calm glow goes on for as long as it has a reason, and changes so slowly that more pictures would look no different.
    private static let calmPictures = CAFrameRateRange(minimum: 10, maximum: 24, preferred: 20)
    static let calmKey = "calm"

    private let breath: Breath
    private let isCalm: Bool
    private let shape: NotchShape
    private let form: CGRect
    /// Not `bounds`: a window that is still being made gives its view no size, and the mask would then keep the inside in place of the outside.
    private let whole: CGRect

    /// `form` is where the shape stands in this view, counted from below. With `isCalm` nothing of it moves.
    init(_ breath: Breath, isCalm: Bool = false, around shape: NotchShape, form: CGRect, size: CGSize) {
        (self.breath, self.isCalm, self.shape, self.form, whole) = (breath, isCalm, shape, form, CGRect(origin: .zero, size: size))
        super.init(frame: whole)
        wantsLayer = true
        layerUsesCoreImageFilters = true
    }

    /// Core Animation drops what is to move in a layer that stands in no window.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil, layer?.sublayers == nil { layer?.addSublayer(light()) }
    }

    /// From now on the glow breathes by itself, until the view is gone. Its colours stand still, so each layer is blurred once and kept as a picture.
    func breatheCalmly() {
        for (layer, band) in zip(layer?.sublayers?.first?.sublayers ?? [], Band.all) {
            layer.rasterizationScale = window?.backingScaleFactor ?? 2
            layer.shouldRasterize = true
            let course = CAKeyframeAnimation(keyPath: "opacity"), steps = 40
            course.values = (0...steps).map { pow(Breath.calmPower(at: Double($0) / Double(steps) * Breath.calmLength), band.fading) }
            course.duration = Breath.calmLength
            course.repeatCount = .infinity
            course.preferredFrameRateRange = Self.calmPictures
            layer.add(course, forKey: Self.calmKey)
        }
    }

    private func light() -> CALayer {
        let turned = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: form.minX, ty: form.maxY), local = CGRect(origin: .zero, size: form.size)
        let contour = shape.contour(in: local).applying(turned).cgPath
        let light = CALayer()
        light.frame = whole
        light.mask = Self.outside(of: shape.path(in: local).applying(turned).cgPath, in: whole)
        for band in Band.all { light.addSublayer(layer(band, along: contour)) }
        return light
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("not from a file") }

    /// The shape itself stays as it is: the capsule is of glass, and the glow would shine through it.
    private static func outside(of shape: CGPath, in whole: CGRect) -> CALayer {
        let path = CGMutablePath(), mask = CAShapeLayer()
        path.addRect(whole)
        path.addPath(shape)
        mask.frame = whole
        mask.path = path
        mask.fillRule = .evenOdd
        return mask
    }

    private func layer(_ band: Band, along contour: CGPath) -> CALayer {
        let layer = CALayer()
        layer.frame = whole
        if let blur = CIFilter(name: "CIGaussianBlur", parameters: [kCIInputRadiusKey: band.blur]) { layer.filters = [blur] }
        for part in 0..<band.parts {
            let count = Double(band.parts), line = CAShapeLayer()
            line.frame = whole
            line.path = contour
            line.fillColor = nil
            line.lineWidth = band.width
            line.strokeStart = Double(part) / count
            line.strokeEnd = min(1, (Double(part) + 1.15) / count) // or a seam would be seen between two
            run(line, "strokeColor", each: Self.shadesASecond) { [breath] time in
                let shade = breath.shade(at: (Double(part) + 0.5) / count, time: time)
                return NSColor(hue: shade.hue, saturation: 0.92 - band.white * shade.light, brightness: 1, alpha: 0.45 + 0.55 * shade.light).cgColor
            }
            layer.addSublayer(line)
        }
        run(layer, "opacity", each: Self.powersASecond) { [breath] in pow(breath.power(at: $0), band.fading) }
        return layer
    }

    /// The layer has the last value from the beginning: that is what stays.
    private func run(_ layer: CALayer, _ key: String, each rate: Double, value: (Double) -> Any) {
        layer.setValue(value(Breath.length), forKey: key)
        if isCalm { return }
        let course = CAKeyframeAnimation(keyPath: key), steps = Int((Breath.length * rate).rounded(.up))
        course.values = (0...steps).map { value(Double($0) / Double(steps) * Breath.length) }
        course.duration = Breath.length
        layer.add(course, forKey: key)
    }
}
