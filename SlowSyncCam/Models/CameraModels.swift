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
    case clippedMin // Scene too bright even at minISO
    case capped     // Hit user's Max Auto ISO ceiling (ideal for flash in dark rooms)
    case clippedMax // Scene too dark even at hardware maxISO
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
    let syncMode: TorchSyncMode
    let pulseMs: Double
    let torchLevel: Float
    let brightViewfinder: Bool

    static let builtIn: [ShootingPreset] = [
        ShootingPreset(
            name: "Street Auto-ISO Rear",
            subtitle: "1/8s · Auto ISO (Cap 200, -0.7 EV) · Rear 75ms",
            icon: "sparkles",
            exposureMode: .shutterPriority,
            shutterSeconds: 0.125,
            iso: 64,
            evCompensation: -0.7,
            maxAutoISO: .iso200,
            syncMode: .rearCurtain,
            pulseMs: 75,
            torchLevel: 1.0,
            brightViewfinder: true
        ),
        ShootingPreset(
            name: "Snap 1/10s Front Sync",
            subtitle: "1/10s · Auto ISO (Cap 200, -0.7 EV) · Front 70ms",
            icon: "bolt.fill",
            exposureMode: .shutterPriority,
            shutterSeconds: 0.1,
            iso: 64,
            evCompensation: -0.7,
            maxAutoISO: .iso200,
            syncMode: .frontCurtain,
            pulseMs: 70,
            torchLevel: 1.0,
            brightViewfinder: true
        ),
        ShootingPreset(
            name: "Dark Room Flash Safe",
            subtitle: "1/4s · Auto ISO (Cap 100, -1.0 EV) · Front 60ms",
            icon: "camera.aperture",
            exposureMode: .shutterPriority,
            shutterSeconds: 0.25,
            iso: 50,
            evCompensation: -1.0,
            maxAutoISO: .iso100,
            syncMode: .frontCurtain,
            pulseMs: 60,
            torchLevel: 1.0,
            brightViewfinder: true
        ),
        ShootingPreset(
            name: "Light Trail Drama",
            subtitle: "1.0s · Manual ISO 32 · Rear 90ms",
            icon: "rays",
            exposureMode: .manual,
            shutterSeconds: 1.0,
            iso: 32,
            evCompensation: 0.0,
            maxAutoISO: .iso200,
            syncMode: .rearCurtain,
            pulseMs: 90,
            torchLevel: 1.0,
            brightViewfinder: true
        ),
        ShootingPreset(
            name: "Pure Long Exposure",
            subtitle: "1.0s · Auto ISO (Cap 800, 0 EV) · Torch Off",
            icon: "moon.stars.fill",
            exposureMode: .shutterPriority,
            shutterSeconds: 1.0,
            iso: 50,
            evCompensation: 0.0,
            maxAutoISO: .iso800,
            syncMode: .off,
            pulseMs: 60,
            torchLevel: 1.0,
            brightViewfinder: false
        ),
        ShootingPreset(
            name: "Auto Casual",
            subtitle: "Auto Shutter & ISO · Torch Off",
            icon: "a.circle.fill",
            exposureMode: .auto,
            shutterSeconds: 1.0 / 60.0,
            iso: 100,
            evCompensation: 0.0,
            maxAutoISO: .unlimited,
            syncMode: .off,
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
