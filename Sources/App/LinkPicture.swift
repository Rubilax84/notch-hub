import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins

/// A link as a QR code, one pixel for each of its squares, with the white around it that a camera needs. Made on this Mac.
enum LinkPicture {
    @concurrent static func make(of link: URL) async -> CGImage? {
        let code = CIFilter.qrCodeGenerator()
        (code.message, code.correctionLevel) = (Data(link.absoluteString.utf8), "M")
        guard let picture = code.outputImage else { return nil }
        let edge = picture.extent.insetBy(dx: -3, dy: -3)
        return CIContext(options: [.useSoftwareRenderer: true]).createCGImage(picture.composited(over: CIImage(color: .white).cropped(to: edge)), from: edge)
    }
}
