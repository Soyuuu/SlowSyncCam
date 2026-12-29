import AVFoundation
import Foundation
import UIKit

enum ExposureControlMode: String, CaseIterable, Identifiable {
    case auto = "A"
    case shutterPriority = "S"
    case manual = "M"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .auto: return "AUTO"
        case .shutterPriority: return "AUTO ISO"
        case .manual: return "MANUAL"
        }
    }
}

enum AutoISOCapOption: Int, CaseIterable, Identifiable {
    case iso100 = 100
    case iso200 = 200
    case iso400 = 400
    case iso800 = 800
    case unlimited = 0

    var id: Int { rawValue }

    var label: String {
        rawValue == 0 ? "Max" : "\(rawValue)"
    }

    var floatValue: Float? {
        rawValue == 0 ? nil : Float(rawValue)
    }
}

enum FlashEngine: String, CaseIterable, Identifiable {
    case liveTrail = "Live Trail"
    case instantFreeze = "Instant"
    case trueStrobe = "Strobe"
    case torchPulse = "Torch"

    var id: String { rawValue }

    var fullLabel: String {
        switch self {
        case .liveTrail: return "LIVE TRAIL ⚡ (0ms Lag · Live Preview)"
        case .instantFreeze: return "INSTANT FREEZE ⚡ (0ms Pre-Flash)"
        case .trueStrobe: return "TRUE STROBE + TRAIL"
        case .torchPulse: return "TORCH PULSE SYNC (1-Frame)"
        }
    }
}

enum LiveTrailDurationOption: Double, CaseIterable, Identifiable {
    case d025 = 0.25
    case d050 = 0.5
    case d100 = 1.0
    case d200 = 2.0
    case d400 = 4.0

    var id: Double { rawValue }

    var label: String {
        switch self {
        case .d025: return "0.25s"
        case .d050: return "0.5s"
        case .d100: return "1.0s"
        case .d200: return "2.0s"
        case .d400: return "4.0s"
        }
    }
}

enum FreezeShutterOption: String, CaseIterable, Identifiable {
    case s125 = "1/125s"
    case s160 = "1/160s"
    case s250 = "1/250s"

    var id: String { rawValue }

    var seconds: Double {
        switch self {
        case .s125: return 1.0 / 125.0
        case .s160: return 1.0 / 160.0
        case .s250: return 1.0 / 250.0
        }
    }
}

enum FreezeISOOption: Int, CaseIterable, Identifiable {
    case iso400 = 400
    case iso800 = 800
    case iso1200 = 1200
    case iso1600 = 1600

    var id: Int { rawValue }

    var label: String { "\(rawValue)" }
    var floatValue: Float { Float(rawValue) }
}

enum StrobeBlendMode: String, CaseIterable, Identifiable {
    case lighten = "Lighten"
    case screen = "Screen"
    case balanced = "Balanced"

    var id: String { rawValue }

    var description: String {
        switch self {
        case .lighten: return "Subjek strobe super tajam + jejak cahaya bersih"
        case .screen: return "Efek glowing sinematik ala double-exposure film"
        case .balanced: return "Motion blur lembut & jejak cahaya seimbang"
        }
    }
}

enum CameraLens: String, CaseIterable, Identifiable {
    case ultraWide = "0.5×"
    case wide = "1×"
    case telephoto = "2×"

    var id: String { rawValue }

    var deviceType: AVCaptureDevice.DeviceType {
        switch self {
        case .ultraWide: return .builtInUltraWideCamera
        case .wide: return .builtInWideAngleCamera
        case .telephoto: return .builtInTelephotoCamera
        }
    }

    var focalLabel: String {
        switch self {
        case .ultraWide: return "13mm"
        case .wide: return "26mm"
        case .telephoto: return "52mm"
        }
    }
}

enum TorchSyncMode: String, CaseIterable, Identifiable {
    case frontCurtain = "Front"
    case rearCurtain = "Rear"
    case continuous = "Hold"
    case off = "Off"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .frontCurtain: return "Kedip awal shutter (freeze dulu, trail di belakang)"
        case .rearCurtain: return "Kedip akhir shutter (trail dulu, freeze di akhir)"
        case .continuous: return "LED menyala penuh selama shutter terbuka"
        case .off: return "Pure slow shutter tanpa LED torch"
        }
    }

    var iconName: String {
        switch self {
        case .frontCurtain: return "bolt.fill"
        case .rearCurtain: return "bolt.badge.clock.fill"
        case .continuous: return "flashlight.on.fill"
        case .off: return "bolt.slash.fill"
        }
    }
}

enum ControlTab: String, CaseIterable, Identifiable {
    case shutter = "S"
    case iso = "ISO"
    case flash = "FLASH"
    case focus = "MF"
    case wb = "WB"

    var id: String { rawValue }
}

enum SelfTimerOption: Int, CaseIterable, Identifiable {
    case off = 0
    case three = 3
    case ten = 10

    var id: Int { rawValue }

    var label: String {
        rawValue == 0 ? "Off" : "\(rawValue)s"
    }
}

enum PhotoFormatOption: String, CaseIterable, Identifiable {
    case heif = "HEIF"
    case jpeg = "JPEG"
    case raw = "RAW"
    case rawPlusJpeg = "RAW+"

    var id: String { rawValue }

    var includesRAW: Bool {
        self == .raw || self == .rawPlusJpeg
    }

    var descriptionLabel: String {
        switch self {
        case .heif: return "HEIF"
        case .jpeg: return "JPEG"
        case .raw: return "RAW (DNG 12-bit)"
        case .rawPlusJpeg: return "RAW + JPEG"
        }
    }
}

enum AutoISOLimitState {
    case normal
    case clippedMin
    case capped
    case clippedMax
}

struct ShootingPreset: Identifiable {
    let id = UUID()
    let name: String
    let subtitle: String
    let icon: String
    let exposureMode: ExposureControlMode
    let shutterSeconds: Double
    let iso: Float
    let evCompensation: Float
    let maxAutoISO: AutoISOCapOption
    let flashEngine: FlashEngine
    let syncMode: TorchSyncMode
    let strobeBlendMode: StrobeBlendMode
    let strobeTrailIntensity: Double
    let pulseMs: Double
    let torchLevel: Float
    let brightViewfinder: Bool

    static let builtIn: [ShootingPreset] = [
        ShootingPreset(
            name: "Live Trail Spin (1.0s · 0ms Gap)",
            subtitle: "Front Freeze → 1.0s Live Swirl · Lighten",
            icon: "hurricane",
            exposureMode: .shutterPriority,
            shutterSeconds: 0.25,
            iso: 64,
            evCompensation: -0.7,
            maxAutoISO: .iso200,
            flashEngine: .liveTrail,
            syncMode: .frontCurtain,
            strobeBlendMode: .lighten,
            strobeTrailIntensity: 0.85,
            pulseMs: 75,
            torchLevel: 1.0,
            brightViewfinder: true
        ),
        ShootingPreset(
            name: "Instant Freeze Front (0 Pre-Flash)",
            subtitle: "1/160s Torch Freeze → 1/4s Trail · Lighten",
            icon: "bolt.circle.fill",
            exposureMode: .shutterPriority,
            shutterSeconds: 0.25,
            iso: 64,
            evCompensation: -0.7,
            maxAutoISO: .iso200,
            flashEngine: .instantFreeze,
            syncMode: .frontCurtain,
            strobeBlendMode: .lighten,
            strobeTrailIntensity: 0.85,
            pulseMs: 75,
            torchLevel: 1.0,
            brightViewfinder: true
        ),
        ShootingPreset(
            name: "True Strobe Rear Sync",
            subtitle: "1/4s Trail → Hardware Flash Strobe · Lighten",
            icon: "bolt.shield.fill",
            exposureMode: .shutterPriority,
            shutterSeconds: 0.25,
            iso: 64,
            evCompensation: -0.7,
            maxAutoISO: .iso200,
            flashEngine: .trueStrobe,
            syncMode: .rearCurtain,
            strobeBlendMode: .lighten,
            strobeTrailIntensity: 0.85,
            pulseMs: 75,
            torchLevel: 1.0,
            brightViewfinder: true
        ),
        ShootingPreset(
            name: "True Strobe Party Freeze",
            subtitle: "Hardware Flash Strobe → 1/2s Trail · Screen",
            icon: "sparkles",
            exposureMode: .shutterPriority,
            shutterSeconds: 0.5,
            iso: 64,
            evCompensation: -1.0,
            maxAutoISO: .iso200,
            flashEngine: .trueStrobe,
            syncMode: .frontCurtain,
            strobeBlendMode: .screen,
            strobeTrailIntensity: 0.85,
            pulseMs: 75,
            torchLevel: 1.0,
            brightViewfinder: true
        ),
        ShootingPreset(
            name: "Torch 1/10s Front Sync",
            subtitle: "1/10s · Auto ISO (Cap 200) · Torch 50ms",
            icon: "bolt.fill",
            exposureMode: .shutterPriority,
            shutterSeconds: 0.1,
            iso: 64,
            evCompensation: -0.7,
            maxAutoISO: .iso200,
            flashEngine: .torchPulse,
            syncMode: .frontCurtain,
            strobeBlendMode: .lighten,
            strobeTrailIntensity: 0.85,
            pulseMs: 50,
            torchLevel: 1.0,
            brightViewfinder: true
        ),
        ShootingPreset(
            name: "Torch Street Rear",
            subtitle: "1/8s · Auto ISO (Cap 200) · Rear 70ms",
            icon: "camera.aperture",
            exposureMode: .shutterPriority,
            shutterSeconds: 0.125,
            iso: 64,
            evCompensation: -0.7,
            maxAutoISO: .iso200,
            flashEngine: .torchPulse,
            syncMode: .rearCurtain,
            strobeBlendMode: .lighten,
            strobeTrailIntensity: 0.85,
            pulseMs: 70,
            torchLevel: 1.0,
            brightViewfinder: true
        ),
        ShootingPreset(
            name: "Light Trail Drama (1s)",
            subtitle: "1.0s · Manual ISO 32 · True Strobe Rear",
            icon: "rays",
            exposureMode: .manual,
            shutterSeconds: 1.0,
            iso: 32,
            evCompensation: 0.0,
            maxAutoISO: .iso200,
            flashEngine: .trueStrobe,
            syncMode: .rearCurtain,
            strobeBlendMode: .lighten,
            strobeTrailIntensity: 0.90,
            pulseMs: 90,
            torchLevel: 1.0,
            brightViewfinder: true
        ),
        ShootingPreset(
            name: "Pure Long Exposure",
            subtitle: "1.0s · Auto ISO (Cap 800) · Flash Off",
            icon: "moon.stars.fill",
            exposureMode: .shutterPriority,
            shutterSeconds: 1.0,
            iso: 50,
            evCompensation: 0.0,
            maxAutoISO: .iso800,
            flashEngine: .torchPulse,
            syncMode: .off,
            strobeBlendMode: .lighten,
            strobeTrailIntensity: 0.85,
            pulseMs: 60,
            torchLevel: 1.0,
            brightViewfinder: false
        )
    ]
}

struct CapturedShotInfo {
    let image: UIImage
    let shutterText: String
    let isoText: String
    let lensText: String
    let syncText: String
    let formatText: String
    let timingText: String
    let timestamp: Date
}

enum ShutterFormatter {
    static let quickPresets: [Double] = [
        1.0 / 500.0,
        1.0 / 125.0,
        1.0 / 60.0,
        1.0 / 30.0,
        1.0 / 15.0,
        1.0 / 10.0,
        1.0 / 8.0,
        1.0 / 4.0,
        1.0 / 2.0,
        1.0
    ]

    static func format(_ seconds: Double) -> String {
        if seconds >= 0.99 {
            return String(format: "%.1fs", seconds)
        } else if seconds >= 0.3 {
            let denom = Int((1.0 / seconds).rounded())
            if denom <= 2 {
                return String(format: "%.2fs", seconds)
            }
            return "1/\(denom)s"
        } else {
            let denom = max(1, Int((1.0 / max(seconds, 0.00001)).rounded()))
            return "1/\(denom)s"
        }
    }
}
