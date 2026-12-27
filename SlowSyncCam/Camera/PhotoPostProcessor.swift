import CoreImage
import ImageIO
import UniformTypeIdentifiers
import UIKit

enum PhotoPostProcessor {
    private static let ciContext = CIContext(options: [
        .useSoftwareRenderer: false
    ])

    /// Fixes flat/pale bracket contrast on HEIF/JPEG and optionally applies Flash HDR highlight protection,
    /// while preserving 100% of original EXIF metadata and orientation.
    static func process(
        data: Data,
        isHEIF: Bool,
        wasBracketCapture: Bool,
        hdrEnabled: Bool
    ) -> Data {
        // If standard (non-bracket) capture and HDR is off, keep Apple's native output untouched
        guard wasBracketCapture || hdrEnabled else {
            return data
        }

        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let baseImage = CIImage(data: data) else {
            return data
        }

        let originalProps = (CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]) ?? [:]
        var image = baseImage

        // 1. Optional Flash HDR: compress overly bright flash highlights without lifting shadows
        if hdrEnabled, let highlightFilter = CIFilter(name: "CIHighlightShadowAdjust") {
            highlightFilter.setValue(image, forKey: kCIInputImageKey)
            highlightFilter.setValue(0.72, forKey: "inputHighlightAmount")
            highlightFilter.setValue(0.0, forKey: "inputShadowAmount")
            highlightFilter.setValue(1.8, forKey: "inputRadius")
            if let out = highlightFilter.outputImage {
                image = out
            }
        }

        // 2. Restore clean black-point & filmic S-curve so Bright VF bracket shots never look pale/washed-out
        if wasBracketCapture, let curve = CIFilter(name: "CIToneCurve") {
            curve.setValue(image, forKey: kCIInputImageKey)
            curve.setValue(CIVector(x: 0.00, y: 0.00), forKey: "inputPoint0")
            curve.setValue(CIVector(x: 0.22, y: hdrEnabled ? 0.185 : 0.195), forKey: "inputPoint1")
            curve.setValue(CIVector(x: 0.50, y: 0.50), forKey: "inputPoint2")
            curve.setValue(CIVector(x: 0.78, y: hdrEnabled ? 0.785 : 0.80), forKey: "inputPoint3")
            curve.setValue(CIVector(x: 1.00, y: hdrEnabled ? 0.985 : 1.00), forKey: "inputPoint4")
            if let out = curve.outputImage {
                image = out
            }
        }

        // 3. Subtle natural contrast & saturation restore
        if let colorFilter = CIFilter(name: "CIColorControls") {
            colorFilter.setValue(image, forKey: kCIInputImageKey)
            colorFilter.setValue(hdrEnabled ? 1.08 : 1.05, forKey: kCIInputContrastKey)
            colorFilter.setValue(hdrEnabled ? 1.07 : 1.04, forKey: kCIInputSaturationKey)
            colorFilter.setValue(wasBracketCapture ? -0.015 : 0.0, forKey: kCIInputBrightnessKey)
            if let out = colorFilter.outputImage {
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
