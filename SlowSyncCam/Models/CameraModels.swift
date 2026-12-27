import AVFoundation
import Foundation
import UIKit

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

    var id: String { rawValue }
}

struct ShootingPreset: Identifiable {
    let id = UUID()
    let name: String
    let subtitle: String
    let icon: String
    let manualExposure: Bool
    let shutterSeconds: Double
    let iso: Float
    let syncMode: TorchSyncMode
    let pulseMs: Double
    let torchLevel: Float
    let brightViewfinder: Bool

    static let builtIn: [ShootingPreset] = [
        ShootingPreset(
            name: "Street Rear-Sync",
            subtitle: "1/4s · ISO 64 · Rear Pulse 75ms",
            icon: "sparkles",
            manualExposure: true,
            shutterSeconds: 0.25,
            iso: 64,
            syncMode: .rearCurtain,
            pulseMs: 75,
            torchLevel: 1.0,
            brightViewfinder: true
        ),
        ShootingPreset(
            name: "Party Freeze",
            subtitle: "1/2s · ISO 50 · Front Pulse 55ms",
            icon: "bolt.fill",
            manualExposure: true,
            shutterSeconds: 0.5,
            iso: 50,
            syncMode: .frontCurtain,
            pulseMs: 55,
            torchLevel: 1.0,
            brightViewfinder: true
        ),
        ShootingPreset(
            name: "Light Trail Drama",
            subtitle: "1.0s · ISO 32 · Rear Pulse 90ms",
            icon: "rays",
            manualExposure: true,
            shutterSeconds: 1.0,
            iso: 32,
            syncMode: .rearCurtain,
            pulseMs: 90,
            torchLevel: 1.0,
            brightViewfinder: true
        ),
        ShootingPreset(
            name: "Fast Snap Flash",
            subtitle: "1/15s · ISO 100 · Front Pulse 45ms",
            icon: "camera.aperture",
            manualExposure: true,
            shutterSeconds: 1.0 / 15.0,
            iso: 100,
            syncMode: .frontCurtain,
            pulseMs: 45,
            torchLevel: 1.0,
            brightViewfinder: true
        ),
        ShootingPreset(
            name: "Pure Long Exposure",
            subtitle: "1.0s · ISO 50 · Torch Off",
            icon: "moon.stars.fill",
            manualExposure: true,
            shutterSeconds: 1.0,
            iso: 50,
            syncMode: .off,
            pulseMs: 60,
            torchLevel: 1.0,
            brightViewfinder: false
        ),
        ShootingPreset(
            name: "Auto Casual",
            subtitle: "Auto Shutter & ISO · Torch Off",
            icon: "a.circle.fill",
            manualExposure: false,
            shutterSeconds: 1.0 / 60.0,
            iso: 100,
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
    let timestamp: Date
}

enum ShutterFormatter {
    static let quickPresets: [Double] = [
        1.0 / 500.0,
        1.0 / 125.0,
        1.0 / 60.0,
        1.0 / 30.0,
        1.0 / 15.0,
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
