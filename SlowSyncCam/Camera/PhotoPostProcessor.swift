import CoreImage
import ImageIO
import UniformTypeIdentifiers
import UIKit

enum PhotoPostProcessor {
    private static let ciContext = CIContext(options: [
        .useSoftwareRenderer: false
    ])

    /// When Flash HDR is OFF, returns the native camera output untouched (natural contrast, no crushed shadows).
    /// When Flash HDR is ON, gently rolls off harsh flash highlights using Apple's linear-safe CIHighlightShadowAdjust
    /// while preserving 100% of EXIF metadata & orientation.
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
        let outputImage = applySoftHDR(to: baseImage)
        return encode(outputImage, extent: baseImage.extent, properties: originalProps, isHEIF: isHEIF) ?? data
    }

    /// Blends a crisp hardware-strobe freeze frame with a slow-shutter motion/light-trail frame,
    /// preserving the sharp strobe-lit subject while layering clean motion trails and original EXIF metadata.
    static func blendStrobeAndTrail(
        strobeData: Data,
        trailData: Data,
        blendMode: StrobeBlendMode,
        trailIntensity: Double,
        isHEIF: Bool,
        hdrEnabled: Bool
    ) -> Data? {
        guard let strobeSource = CGImageSourceCreateWithData(strobeData as CFData, nil),
              let strobeBase = CIImage(data: strobeData),
              let rawTrail = CIImage(data: trailData) else {
            return nil
        }

        let originalProps = (CGImageSourceCopyPropertiesAtIndex(strobeSource, 0, nil) as? [CFString: Any]) ?? [:]
        let extent = strobeBase.extent

        // Ensure trail image matches strobe pixel dimensions cleanly
        var trail = rawTrail
        if trail.extent.size != extent.size && trail.extent.width > 0 && trail.extent.height > 0 {
            let sx = extent.width / trail.extent.width
            let sy = extent.height / trail.extent.height
            trail = trail.transformed(by: CGAffineTransform(scaleX: sx, y: sy))
        }

        let intensity = CGFloat(max(0.15, min(1.0, trailIntensity)))
        var blended = strobeBase

        switch blendMode {
        case .lighten:
            // Scale trail RGB cleanly in linear space so bright light trails appear without washing out the sharp subject
            let scaledTrail = scaleRGB(trail, factor: intensity)
            if let filter = CIFilter(name: "CILightenBlendMode") {
                filter.setValue(scaledTrail, forKey: kCIInputImageKey)
                filter.setValue(strobeBase, forKey: kCIInputBackgroundImageKey)
                if let out = filter.outputImage {
                    blended = out
                }
            }

        case .screen:
            // Dreamy film-style glowing double exposure
            let scaledTrail = scaleRGB(trail, factor: intensity * 0.82)
            if let filter = CIFilter(name: "CIScreenBlendMode") {
                filter.setValue(scaledTrail, forKey: kCIInputImageKey)
                filter.setValue(strobeBase, forKey: kCIInputBackgroundImageKey)
                if let out = filter.outputImage {
                    blended = out
                }
            }

        case .balanced:
            // Soft ambient motion blur layer + bright light-trail highlights on top
            let softTrail = scaleAlpha(trail, alpha: intensity * 0.42)
            if let over = CIFilter(name: "CISourceOverCompositing") {
                over.setValue(softTrail, forKey: kCIInputImageKey)
                over.setValue(strobeBase, forKey: kCIInputBackgroundImageKey)
                if let baseWithBlur = over.outputImage {
                    let brightTrail = scaleRGB(trail, factor: intensity * 0.9)
                    if let lighten = CIFilter(name: "CILightenBlendMode") {
                        lighten.setValue(brightTrail, forKey: kCIInputImageKey)
                        lighten.setValue(baseWithBlur, forKey: kCIInputBackgroundImageKey)
                        if let out = lighten.outputImage {
                            blended = out
                        }
                    } else {
                        blended = baseWithBlur
                    }
                }
            }
        }

        if hdrEnabled {
            blended = applySoftHDR(to: blended)
        }

        return encode(blended, extent: extent, properties: originalProps, isHEIF: isHEIF)
    }

    private static func scaleRGB(_ image: CIImage, factor: CGFloat) -> CIImage {
        guard let matrix = CIFilter(name: "CIColorMatrix") else { return image }
        matrix.setValue(image, forKey: kCIInputImageKey)
        matrix.setValue(CIVector(x: factor, y: 0, z: 0, w: 0), forKey: "inputRVector")
        matrix.setValue(CIVector(x: 0, y: factor, z: 0, w: 0), forKey: "inputGVector")
        matrix.setValue(CIVector(x: 0, y: 0, z: factor, w: 0), forKey: "inputBVector")
        matrix.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        return matrix.outputImage ?? image
    }

    private static func scaleAlpha(_ image: CIImage, alpha: CGFloat) -> CIImage {
        guard let matrix = CIFilter(name: "CIColorMatrix") else { return image }
        matrix.setValue(image, forKey: kCIInputImageKey)
        matrix.setValue(CIVector(x: 1, y: 0, z: 0, w: 0), forKey: "inputRVector")
        matrix.setValue(CIVector(x: 0, y: 1, z: 0, w: 0), forKey: "inputGVector")
        matrix.setValue(CIVector(x: 0, y: 0, z: 1, w: 0), forKey: "inputBVector")
        matrix.setValue(CIVector(x: 0, y: 0, z: 0, w: alpha), forKey: "inputAVector")
        return matrix.outputImage ?? image
    }

    private static func applySoftHDR(to image: CIImage) -> CIImage {
        guard let hdrFilter = CIFilter(name: "CIHighlightShadowAdjust") else { return image }
        hdrFilter.setValue(image, forKey: kCIInputImageKey)
        hdrFilter.setValue(0.80, forKey: "inputHighlightAmount")
        hdrFilter.setValue(0.05, forKey: "inputShadowAmount")
        return hdrFilter.outputImage ?? image
    }

    private static func encode(
        _ image: CIImage,
        extent: CGRect,
        properties: [CFString: Any],
        isHEIF: Bool
    ) -> Data? {
        guard let cgImage = ciContext.createCGImage(image, from: extent) else {
            return nil
        }

        let targetType: CFString = isHEIF ? UTType.heic.identifier as CFString : UTType.jpeg.identifier as CFString
        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(mutableData, targetType, 1, nil) else {
            return nil
        }

        var outputProps = properties
        outputProps[kCGImageDestinationLossyCompressionQuality] = 0.94

        CGImageDestinationAddImage(dest, cgImage, outputProps as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            return nil
        }

        return mutableData as Data
    }

    /// Flattens a CVPixelBuffer into a CGImage on the GPU for constant-memory real-time Live Trail accumulation.
    static func makeCGImage(from pixelBuffer: CVPixelBuffer) -> CGImage? {
        let ci = CIImage(cvPixelBuffer: pixelBuffer)
        return ciContext.createCGImage(ci, from: ci.extent)
    }

    /// Blends an incoming live video frame onto an accumulated CGImage using GPU CoreImage,
    /// flattening back to a CGImage each step so RAM stays flat even across 120+ frames.
    static func accumulateLiveFrame(
        accumulated: CGImage?,
        incoming: CVPixelBuffer,
        blendMode: StrobeBlendMode,
        trailIntensity: Double,
        frameCount: Int
    ) -> CGImage? {
        let incomingCI = CIImage(cvPixelBuffer: incoming)
        guard let baseCG = accumulated else {
            return ciContext.createCGImage(incomingCI, from: incomingCI.extent)
        }

        let baseCI = CIImage(cgImage: baseCG)
        let extent = baseCI.extent
        var frameCI = incomingCI
        if frameCI.extent.size != extent.size && frameCI.extent.width > 0 && frameCI.extent.height > 0 {
            let sx = extent.width / frameCI.extent.width
            let sy = extent.height / frameCI.extent.height
            frameCI = frameCI.transformed(by: CGAffineTransform(scaleX: sx, y: sy))
        }

        let intensity = CGFloat(max(0.2, min(1.0, trailIntensity)))
        var resultCI = baseCI

        switch blendMode {
        case .lighten:
            let scaled = scaleRGB(frameCI, factor: intensity)
            if let f = CIFilter(name: "CILightenBlendMode") {
                f.setValue(scaled, forKey: kCIInputImageKey)
                f.setValue(baseCI, forKey: kCIInputBackgroundImageKey)
                if let out = f.outputImage { resultCI = out }
            }

        case .screen:
            // Controlled per-frame gain so multi-frame screen trails glow cinematically without blowing white
            let perFrameGain = min(0.28, intensity * 0.24)
            let scaled = scaleRGB(frameCI, factor: perFrameGain)
            if let f = CIFilter(name: "CIScreenBlendMode") {
                f.setValue(scaled, forKey: kCIInputImageKey)
                f.setValue(baseCI, forKey: kCIInputBackgroundImageKey)
                if let out = f.outputImage { resultCI = out }
            }

        case .balanced:
            // Smooth running average for motion blur + lighten highlights for crisp light streaks
            let weight = min(0.25, max(0.06, intensity / CGFloat(max(2, frameCount))))
            let soft = scaleAlpha(frameCI, alpha: weight)
            if let over = CIFilter(name: "CISourceOverCompositing") {
                over.setValue(soft, forKey: kCIInputImageKey)
                over.setValue(baseCI, forKey: kCIInputBackgroundImageKey)
                if let avg = over.outputImage {
                    let bright = scaleRGB(frameCI, factor: intensity * 0.92)
                    if let lighten = CIFilter(name: "CILightenBlendMode") {
                        lighten.setValue(bright, forKey: kCIInputImageKey)
                        lighten.setValue(avg, forKey: kCIInputBackgroundImageKey)
                        if let out = lighten.outputImage { resultCI = out }
                    } else {
                        resultCI = avg
                    }
                }
            }
        }

        return ciContext.createCGImage(resultCI, from: extent)
    }

    /// Finalizes a Live Trail composite (optionally layering a Front/Rear Freeze frame on top + soft HDR) into HEIF/JPEG.
    static func finalizeLiveTrail(
        trailCG: CGImage?,
        freezeCG: CGImage?,
        blendMode: StrobeBlendMode,
        trailIntensity: Double,
        isHEIF: Bool,
        hdrEnabled: Bool
    ) -> Data? {
        let finalCI: CIImage
        let extent: CGRect

        if let freezeCG, let trailCG {
            let freezeCI = CIImage(cgImage: freezeCG)
            var trailCI = CIImage(cgImage: trailCG)
            extent = freezeCI.extent
            if trailCI.extent.size != extent.size && trailCI.extent.width > 0 && trailCI.extent.height > 0 {
                let sx = extent.width / trailCI.extent.width
                let sy = extent.height / trailCI.extent.height
                trailCI = trailCI.transformed(by: CGAffineTransform(scaleX: sx, y: sy))
            }

            let intensity = CGFloat(max(0.2, min(1.0, trailIntensity)))
            var combined = freezeCI

            switch blendMode {
            case .lighten:
                let scaledTrail = scaleRGB(trailCI, factor: intensity)
                if let f = CIFilter(name: "CILightenBlendMode") {
                    f.setValue(scaledTrail, forKey: kCIInputImageKey)
                    f.setValue(freezeCI, forKey: kCIInputBackgroundImageKey)
                    if let out = f.outputImage { combined = out }
                }
            case .screen:
                let scaledTrail = scaleRGB(trailCI, factor: intensity * 0.80)
                if let f = CIFilter(name: "CIScreenBlendMode") {
                    f.setValue(scaledTrail, forKey: kCIInputImageKey)
                    f.setValue(freezeCI, forKey: kCIInputBackgroundImageKey)
                    if let out = f.outputImage { combined = out }
                }
            case .balanced:
                let softTrail = scaleAlpha(trailCI, alpha: intensity * 0.42)
                if let over = CIFilter(name: "CISourceOverCompositing") {
                    over.setValue(softTrail, forKey: kCIInputImageKey)
                    over.setValue(freezeCI, forKey: kCIInputBackgroundImageKey)
                    if let baseWithBlur = over.outputImage {
                        let bright = scaleRGB(trailCI, factor: intensity * 0.90)
                        if let lighten = CIFilter(name: "CILightenBlendMode") {
                            lighten.setValue(bright, forKey: kCIInputImageKey)
                            lighten.setValue(baseWithBlur, forKey: kCIInputBackgroundImageKey)
                            if let out = lighten.outputImage { combined = out }
                        } else {
                            combined = baseWithBlur
                        }
                    }
                }
            }
            finalCI = hdrEnabled ? applySoftHDR(to: combined) : combined
        } else if let solo = trailCG ?? freezeCG {
            let soloCI = CIImage(cgImage: solo)
            extent = soloCI.extent
            finalCI = hdrEnabled ? applySoftHDR(to: soloCI) : soloCI
        } else {
            return nil
        }

        let props: [CFString: Any] = [
            kCGImagePropertyOrientation: 1
        ]
        return encode(finalCI, extent: extent, properties: props, isHEIF: isHEIF)
    }
}
