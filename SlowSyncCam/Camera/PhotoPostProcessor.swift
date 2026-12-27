import CoreImage
import ImageIO
import UniformTypeIdentifiers
import UIKit

enum PhotoPostProcessor {
    private static let ciContext = CIContext(options: [
        .useSoftwareRenderer: false
    ])

    /// When Flash HDR is OFF, returns the native camera output untouched (natural contrast, no crushed shadows).
    /// When Flash HDR is ON, gently rolls off harsh flash highlights and softens deep shadows using
    /// Apple's linear-safe CIHighlightShadowAdjust while preserving 100% of EXIF metadata & orientation.
    static func process(
        data: Data,
        isHEIF: Bool,
        wasBracketCapture: Bool,
        hdrEnabled: Bool
    ) -> Data {
        guard hdrEnabled else {
            return data
        }

        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let baseImage = CIImage(data: data) else {
            return data
        }

        let originalProps = (CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]) ?? [:]
        var image = baseImage

        // Gentle Flash HDR: roll off bright flash speculars + soften deep shadows (auto wide radius = no halos)
        if let hdrFilter = CIFilter(name: "CIHighlightShadowAdjust") {
            hdrFilter.setValue(image, forKey: kCIInputImageKey)
            hdrFilter.setValue(0.78, forKey: "inputHighlightAmount")
            hdrFilter.setValue(0.22, forKey: "inputShadowAmount")
            if let out = hdrFilter.outputImage {
                image = out
            }
        }

        guard let cgImage = ciContext.createCGImage(image, from: baseImage.extent) else {
            return data
        }

        let targetType: CFString = isHEIF ? UTType.heic.identifier as CFString : UTType.jpeg.identifier as CFString
        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(mutableData, targetType, 1, nil) else {
            return data
        }

        var outputProps = originalProps
        outputProps[kCGImageDestinationLossyCompressionQuality] = 0.94

        CGImageDestinationAddImage(dest, cgImage, outputProps as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            return data
        }

        return mutableData as Data
    }
}
