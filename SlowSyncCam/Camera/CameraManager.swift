import AVFoundation
import Photos
import SwiftUI
import UIKit

final class CameraManager: NSObject, ObservableObject {
    let session = AVCaptureSession()

    // MARK: - Published State (UI)
    @Published var isAuthorized = false
    @Published var permissionError: String?
    @Published var isSessionRunning = false
    @Published var isCapturing = false
    @Published var capturePhaseLabel = ""
    @Published var captureProgress: Double = 0.0
    @Published var liveTrailPreviewImage: UIImage?
    @Published var countdownRemaining: Int = 0
    @Published var statusMessage: String?

    // Lens & Hardware Ranges
    @Published var availableLenses: [CameraLens] = [.wide]
    @Published var activeLens: CameraLens = .wide {
        didSet { saveSettings() }
    }
    @Published var minShutterSeconds: Double = 1.0 / 4000.0
    @Published var maxShutterSeconds: Double = 1.0
    @Published var minISO: Float = 32
    @Published var maxISO: Float = 2000
    @Published var supportsManualFocus = true
    @Published var supportsTorch = true
    @Published var supportsRAW = true
    @Published var isOISEnabled = true
    @Published var currentZoomFactor: CGFloat = 1.0
    @Published var maxZoomFactor: CGFloat = 6.0

    // Live Telemetry & Real-time Auto ISO Meter
    @Published var liveShutterSeconds: Double = 1.0 / 60.0
    @Published var liveISO: Float = 100
    @Published var computedAutoISO: Float = 64
    @Published var autoISOLimitState: AutoISOLimitState = .normal

    // Exposure Controls (Auto / Shutter Priority Auto-ISO / Full Manual)
    @Published var exposureMode: ExposureControlMode = .shutterPriority {
        didSet {
            guard !isLoadingSettings else { return }
            saveSettings()
            applyLiveCameraSettings()
        }
    }
    @Published var shutterSeconds: Double = 0.1 {
        didSet {
            guard !isLoadingSettings else { return }
            saveSettings()
            updateLiveAutoISO()
            if exposureMode != .auto && !brightViewfinder {
                applyLiveCameraSettings()
            }
        }
    }
    @Published var iso: Float = 64 {
        didSet {
            guard !isLoadingSettings else { return }
            saveSettings()
            if exposureMode == .manual && !brightViewfinder {
                applyLiveCameraSettings()
            }
        }
    }
    @Published var evCompensation: Float = -0.7 {
        didSet {
            guard !isLoadingSettings else { return }
            saveSettings()
            updateLiveAutoISO()
            if exposureMode == .shutterPriority && !brightViewfinder {
                applyLiveCameraSettings()
            }
        }
    }
    /// Ceiling for Auto ISO so dark rooms don't spike to ISO 2000 and blow out flash-lit subjects.
    @Published var maxAutoISO: AutoISOCapOption = .iso200 {
        didSet {
            guard !isLoadingSettings else { return }
            saveSettings()
            updateLiveAutoISO()
        }
    }
    /// Keeps live viewfinder bright at 30fps while framing; drops into custom exposure on shutter press.
    @Published var brightViewfinder = true {
        didSet {
            guard !isLoadingSettings else { return }
            saveSettings()
            applyLiveCameraSettings()
        }
    }

    // Flash HDR (Highlight Protection toggle for HEIF/JPEG)
    @Published var flashHDREnabled = true {
        didSet { saveSettings() }
    }

    // Flash Engine & Live Trail / Instant Freeze / True Strobe / Torch Controls
    @Published var flashEngine: FlashEngine = .liveTrail {
        didSet { saveSettings() }
    }
    @Published var liveTrailDuration: LiveTrailDurationOption = .d100 {
        didSet { saveSettings() }
    }
    @Published var freezeShutter: FreezeShutterOption = .s160 {
        didSet { saveSettings() }
    }
    @Published var freezeISO: FreezeISOOption = .iso1200 {
        didSet { saveSettings() }
    }
    @Published var strobeBlendMode: StrobeBlendMode = .lighten {
        didSet { saveSettings() }
    }
    @Published var strobeTrailIntensity: Double = 0.85 {
        didSet { saveSettings() }
    }
    @Published var torchSyncMode: TorchSyncMode = .frontCurtain {
        didSet { saveSettings() }
    }
    @Published var torchPulseMs: Double = 75 {
        didSet { saveSettings() }
    }
    @Published var torchLevel: Float = 1.0 {
        didSet { saveSettings() }
    }
    @Published var syncOffsetMs: Double = 0 {
        didSet { saveSettings() }
    }
    @Published var modelingLightOn = false {
        didSet { setModelingLight(modelingLightOn) }
    }

    // Focus Controls
    private var suppressFocusApply = false
    @Published var isAEAFManualLocked = false
    @Published var autoLockOnShutter = true {
        didSet { saveSettings() }
    }
    @Published var isManualFocus = false {
        didSet {
            guard !isLoadingSettings else { return }
            saveSettings()
            if !suppressFocusApply { applyFocusSettings() }
        }
    }
    @Published var focusLensPosition: Float = 0.5 {
        didSet {
            guard !isLoadingSettings else { return }
            saveSettings()
            if isManualFocus { applyFocusSettings() }
        }
    }

    // White Balance Controls
    @Published var isManualWB = false {
        didSet {
            guard !isLoadingSettings else { return }
            saveSettings()
            applyWhiteBalanceSettings()
        }
    }
    @Published var wbTemperature: Float = 5200 {
        didSet {
            guard !isLoadingSettings else { return }
            saveSettings()
            if isManualWB { applyWhiteBalanceSettings() }
        }
    }
    @Published var wbTint: Float = 0 {
        didSet {
            guard !isLoadingSettings else { return }
            saveSettings()
            if isManualWB { applyWhiteBalanceSettings() }
        }
    }

    // Utility Controls
    @Published var selfTimer: SelfTimerOption = .off {
        didSet { saveSettings() }
    }
    @Published var photoFormat: PhotoFormatOption = .heif {
        didSet { saveSettings() }
    }
    @Published var showGrid = true {
        didSet { saveSettings() }
    }

    // Last Capture & Session History
    @Published var lastShot: CapturedShotInfo?
    @Published var sessionShots: [CapturedShotInfo] = []
    @Published var latestLibraryThumbnail: UIImage?

    // MARK: - Private Properties
    private let sessionQueue = DispatchQueue(label: "com.slowsynccam.session", qos: .userInitiated)
    private let torchQueue = DispatchQueue(label: "com.slowsynccam.torch", qos: .userInteractive)
    private let videoOutputQueue = DispatchQueue(label: "com.slowsynccam.videooutput", qos: .userInteractive)
    private let photoOutput = AVCapturePhotoOutput()
    private let videoDataOutput = AVCaptureVideoDataOutput()
    private var videoInput: AVCaptureDeviceInput?
    private var videoDevice: AVCaptureDevice?
    private var telemetryTimer: Timer?
    private var countdownWorkItem: DispatchWorkItem?
    private var progressTimer: Timer?
    private var torchStartWorkItem: DispatchWorkItem?
    private var torchStopWorkItem: DispatchWorkItem?
    private var torchSafetyWorkItem: DispatchWorkItem?
    private var activeCaptureContext: CaptureContext?
    private let hybridLock = NSLock()
    private var hybridState: HybridCaptureState?
    private let liveTrailLock = NSLock()
    private var liveTrailSession: LiveTrailSession?
    private var liveTrailSafetyWorkItem: DispatchWorkItem?
    private var pendingRawData: Data?
    private var pendingProcessedData: Data?
    private var captureLaunchDate: Date?
    private var measuredWillCaptureMs: Int?
    private var statusClearWorkItem: DispatchWorkItem?

    /// Calibrated iPhone 11 Pro bracket pipeline lead (ms) between capturePhoto() and sensor opening.
    private let calibratedPipelineLeadMs: Double = 185.0

    private struct CaptureContext {
        let exposureMode: ExposureControlMode
        let effectiveShutterSeconds: Double
        let effectiveISO: Float
        let lens: CameraLens
        let syncMode: TorchSyncMode
        let pulseMs: Double
        let torchLevel: Float
        let offsetMs: Double
        let effectiveFormat: PhotoFormatOption
        let wasBracketCapture: Bool
        let hdrEnabled: Bool
        let restoreAutoExposureAfterCapture: Bool
        let restoreAutoFocusAfterCapture: Bool
        let restoreAutoWBAfterCapture: Bool
        let restoreModelingLight: Bool
    }

    private enum HybridStage {
        case strobeFirst
        case trailSecond
        case trailFirst
        case strobeSecond
    }

    private struct HybridCaptureState {
        var stage: HybridStage
        let isInstantTorchFreeze: Bool
        let isRearCurtain: Bool
        let exposureMode: ExposureControlMode
        let freezeDuration: CMTime
        let freezeISO: Float
        let trailDuration: CMTime
        let trailSeconds: Double
        let trailISO: Float
        let lens: CameraLens
        let blendMode: StrobeBlendMode
        let trailIntensity: Double
        let isHEIF: Bool
        let hdrEnabled: Bool
        let deviceOrientation: UIDeviceOrientation
        let restoreCustomPreviewAfter: Bool
        let restoreAutoExposureAfter: Bool
        let restoreAutoFocusAfter: Bool
        let restoreAutoWBAfter: Bool
        let restoreModelingLight: Bool
        var strobeUniqueID: Int64?
        var trailUniqueID: Int64?
        var secondShotLaunched: Bool
        var completedShotsCount: Int
        var strobeData: Data?
        var trailData: Data?
    }

    private enum LiveTrailPhase {
        case waitingFrontFreeze
        case accumulatingTrail
        case waitingRearFreeze
        case finishing
    }

    private struct LiveTrailSession {
        var phase: LiveTrailPhase
        let syncMode: TorchSyncMode
        let durationSeconds: Double
        let durationLabel: String
        let freezeDuration: CMTime
        let freezeISO: Float
        let trailShutterSeconds: Double
        let trailISO: Float
        let exposureMode: ExposureControlMode
        let lens: CameraLens
        let blendMode: StrobeBlendMode
        let trailIntensity: Double
        let isHEIF: Bool
        let hdrEnabled: Bool
        let restoreAutoExposureAfter: Bool
        let restoreCustomPreviewAfter: Bool
        let restoreAutoFocusAfter: Bool
        let restoreAutoWBAfter: Bool
        let restoreModelingLight: Bool
        var freezeReadyTime: Date
        var trailStartDate: Date
        var frameCount: Int
        var freezeCG: CGImage?
        var accumulatedCG: CGImage?
    }

    private var isLoadingSettings = false
    private let defaults = UserDefaults.standard

    private enum SettingsKey {
        static let hasSaved = "slowsync.hasSavedSettings"
        static let activeLens = "slowsync.activeLens"
        static let exposureMode = "slowsync.exposureMode"
        static let shutterSeconds = "slowsync.shutterSeconds"
        static let iso = "slowsync.iso"
        static let evCompensation = "slowsync.evCompensation"
        static let maxAutoISO = "slowsync.maxAutoISO"
        static let brightViewfinder = "slowsync.brightViewfinder"
        static let flashHDREnabled = "slowsync.flashHDREnabled"
        static let flashEngine = "slowsync.flashEngine"
        static let liveTrailDuration = "slowsync.liveTrailDuration"
        static let freezeShutter = "slowsync.freezeShutter"
        static let freezeISO = "slowsync.freezeISO"
        static let autoLockOnShutter = "slowsync.autoLockOnShutter"
        static let strobeBlendMode = "slowsync.strobeBlendMode"
        static let strobeTrailIntensity = "slowsync.strobeTrailIntensity"
        static let torchSyncMode = "slowsync.torchSyncMode"
        static let torchPulseMs = "slowsync.torchPulseMs"
        static let torchLevel = "slowsync.torchLevel"
        static let syncOffsetMs = "slowsync.syncOffsetMs"
        static let isManualFocus = "slowsync.isManualFocus"
        static let focusLensPosition = "slowsync.focusLensPosition"
        static let isManualWB = "slowsync.isManualWB"
        static let wbTemperature = "slowsync.wbTemperature"
        static let wbTint = "slowsync.wbTint"
        static let selfTimer = "slowsync.selfTimer"
        static let photoFormat = "slowsync.photoFormat"
        static let showGrid = "slowsync.showGrid"
    }

    override init() {
        super.init()
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        loadSavedSettings()
        discoverLenses()
    }

    private func loadSavedSettings() {
        guard defaults.bool(forKey: SettingsKey.hasSaved) else { return }
        isLoadingSettings = true
        defer { isLoadingSettings = false }

        if let raw = defaults.string(forKey: SettingsKey.activeLens), let lens = CameraLens(rawValue: raw) {
            activeLens = lens
        }
        if let raw = defaults.string(forKey: SettingsKey.exposureMode), let mode = ExposureControlMode(rawValue: raw) {
            exposureMode = mode
        }
        let savedShutter = defaults.double(forKey: SettingsKey.shutterSeconds)
        if savedShutter > 0 {
            shutterSeconds = savedShutter
        }
        let savedISO = defaults.float(forKey: SettingsKey.iso)
        if savedISO > 0 {
            iso = savedISO
        }
        if defaults.object(forKey: SettingsKey.evCompensation) != nil {
            evCompensation = max(-2.0, min(2.0, defaults.float(forKey: SettingsKey.evCompensation)))
        }
        if defaults.object(forKey: SettingsKey.maxAutoISO) != nil,
           let cap = AutoISOCapOption(rawValue: defaults.integer(forKey: SettingsKey.maxAutoISO)) {
            maxAutoISO = cap
        }
        if defaults.object(forKey: SettingsKey.brightViewfinder) != nil {
            brightViewfinder = defaults.bool(forKey: SettingsKey.brightViewfinder)
        }
        if defaults.object(forKey: SettingsKey.flashHDREnabled) != nil {
            flashHDREnabled = defaults.bool(forKey: SettingsKey.flashHDREnabled)
        }
        if let raw = defaults.string(forKey: SettingsKey.flashEngine), let engine = FlashEngine(rawValue: raw) {
            flashEngine = engine
        }
        if defaults.object(forKey: SettingsKey.liveTrailDuration) != nil,
           let dur = LiveTrailDurationOption(rawValue: defaults.double(forKey: SettingsKey.liveTrailDuration)) {
            liveTrailDuration = dur
        }
        if let raw = defaults.string(forKey: SettingsKey.freezeShutter), let fs = FreezeShutterOption(rawValue: raw) {
            freezeShutter = fs
        }
        if defaults.object(forKey: SettingsKey.freezeISO) != nil,
           let fi = FreezeISOOption(rawValue: defaults.integer(forKey: SettingsKey.freezeISO)) {
            freezeISO = fi
        }
        if defaults.object(forKey: SettingsKey.autoLockOnShutter) != nil {
            autoLockOnShutter = defaults.bool(forKey: SettingsKey.autoLockOnShutter)
        }
        if let raw = defaults.string(forKey: SettingsKey.strobeBlendMode), let blend = StrobeBlendMode(rawValue: raw) {
            strobeBlendMode = blend
        }
        let savedTrailIntensity = defaults.double(forKey: SettingsKey.strobeTrailIntensity)
        if savedTrailIntensity >= 0.25 && savedTrailIntensity <= 1.0 {
            strobeTrailIntensity = savedTrailIntensity
        }
        if let raw = defaults.string(forKey: SettingsKey.torchSyncMode), let sync = TorchSyncMode(rawValue: raw) {
            torchSyncMode = sync
        }
        let savedPulse = defaults.double(forKey: SettingsKey.torchPulseMs)
        if savedPulse >= 20 && savedPulse <= 300 {
            torchPulseMs = savedPulse
        }
        let savedLevel = defaults.float(forKey: SettingsKey.torchLevel)
        if savedLevel >= 0.1 && savedLevel <= 1.0 {
            torchLevel = savedLevel
        }
        if defaults.object(forKey: SettingsKey.syncOffsetMs) != nil {
            syncOffsetMs = max(-200, min(300, defaults.double(forKey: SettingsKey.syncOffsetMs)))
        }
        if defaults.object(forKey: SettingsKey.isManualFocus) != nil {
            isManualFocus = defaults.bool(forKey: SettingsKey.isManualFocus)
        }
        if defaults.object(forKey: SettingsKey.focusLensPosition) != nil {
            focusLensPosition = max(0, min(1, defaults.float(forKey: SettingsKey.focusLensPosition)))
        }
        if defaults.object(forKey: SettingsKey.isManualWB) != nil {
            isManualWB = defaults.bool(forKey: SettingsKey.isManualWB)
        }
        let savedTemp = defaults.float(forKey: SettingsKey.wbTemperature)
        if savedTemp >= 2500 && savedTemp <= 8000 {
            wbTemperature = savedTemp
        }
        if defaults.object(forKey: SettingsKey.wbTint) != nil {
            wbTint = max(-50, min(50, defaults.float(forKey: SettingsKey.wbTint)))
        }
        if defaults.object(forKey: SettingsKey.selfTimer) != nil,
           let timer = SelfTimerOption(rawValue: defaults.integer(forKey: SettingsKey.selfTimer)) {
            selfTimer = timer
        }
        if let raw = defaults.string(forKey: SettingsKey.photoFormat), let fmt = PhotoFormatOption(rawValue: raw) {
            photoFormat = fmt
        }
        if defaults.object(forKey: SettingsKey.showGrid) != nil {
            showGrid = defaults.bool(forKey: SettingsKey.showGrid)
        }
    }

    private func saveSettings() {
        guard !isLoadingSettings else { return }
        defaults.set(true, forKey: SettingsKey.hasSaved)
        defaults.set(activeLens.rawValue, forKey: SettingsKey.activeLens)
        defaults.set(exposureMode.rawValue, forKey: SettingsKey.exposureMode)
        defaults.set(shutterSeconds, forKey: SettingsKey.shutterSeconds)
        defaults.set(iso, forKey: SettingsKey.iso)
        defaults.set(evCompensation, forKey: SettingsKey.evCompensation)
        defaults.set(maxAutoISO.rawValue, forKey: SettingsKey.maxAutoISO)
        defaults.set(brightViewfinder, forKey: SettingsKey.brightViewfinder)
        defaults.set(flashHDREnabled, forKey: SettingsKey.flashHDREnabled)
        defaults.set(flashEngine.rawValue, forKey: SettingsKey.flashEngine)
        defaults.set(liveTrailDuration.rawValue, forKey: SettingsKey.liveTrailDuration)
        defaults.set(freezeShutter.rawValue, forKey: SettingsKey.freezeShutter)
        defaults.set(freezeISO.rawValue, forKey: SettingsKey.freezeISO)
        defaults.set(autoLockOnShutter, forKey: SettingsKey.autoLockOnShutter)
        defaults.set(strobeBlendMode.rawValue, forKey: SettingsKey.strobeBlendMode)
        defaults.set(strobeTrailIntensity, forKey: SettingsKey.strobeTrailIntensity)
        defaults.set(torchSyncMode.rawValue, forKey: SettingsKey.torchSyncMode)
        defaults.set(torchPulseMs, forKey: SettingsKey.torchPulseMs)
        defaults.set(torchLevel, forKey: SettingsKey.torchLevel)
        defaults.set(syncOffsetMs, forKey: SettingsKey.syncOffsetMs)
        defaults.set(isManualFocus, forKey: SettingsKey.isManualFocus)
        defaults.set(focusLensPosition, forKey: SettingsKey.focusLensPosition)
        defaults.set(isManualWB, forKey: SettingsKey.isManualWB)
        defaults.set(wbTemperature, forKey: SettingsKey.wbTemperature)
        defaults.set(wbTint, forKey: SettingsKey.wbTint)
        defaults.set(selfTimer.rawValue, forKey: SettingsKey.selfTimer)
        defaults.set(photoFormat.rawValue, forKey: SettingsKey.photoFormat)
        defaults.set(showGrid, forKey: SettingsKey.showGrid)
    }

    deinit {
        telemetryTimer?.invalidate()
        progressTimer?.invalidate()
        UIDevice.current.endGeneratingDeviceOrientationNotifications()
    }

    // MARK: - Setup & Permissions
    func checkPermissionsAndStart() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            DispatchQueue.main.async { self.isAuthorized = true }
            startSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    self?.isAuthorized = granted
                    if !granted {
                        self?.permissionError = "Izin kamera ditolak. Aktifkan di Settings > Privacy > Camera."
                    }
                }
                if granted {
                    self?.startSession()
                }
            }
        default:
            DispatchQueue.main.async {
                self.isAuthorized = false
                self.permissionError = "Akses kamera belum diizinkan. Buka Settings > Privacy > Camera untuk mengaktifkan."
            }
        }

        PHPhotoLibrary.requestAuthorization(for: .readWrite) { [weak self] status in
            if status == .authorized || status == .limited {
                self?.loadLatestLibraryThumbnail()
            }
        }
    }

    func loadLatestLibraryThumbnail() {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard status == .authorized || status == .limited else { return }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let options = PHFetchOptions()
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            options.fetchLimit = 1
            guard let asset = PHAsset.fetchAssets(with: .image, options: options).firstObject else { return }
            let reqOpts = PHImageRequestOptions()
            reqOpts.deliveryMode = .opportunistic
            reqOpts.resizeMode = .fast
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: CGSize(width: 160, height: 160),
                contentMode: .aspectFill,
                options: reqOpts
            ) { img, _ in
                guard let img else { return }
                DispatchQueue.main.async {
                    self?.latestLibraryThumbnail = img
                }
            }
        }
    }

    private func discoverLenses() {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInUltraWideCamera, .builtInWideAngleCamera, .builtInTelephotoCamera],
            mediaType: .video,
            position: .back
        )
        let foundTypes = Set(discovery.devices.map { $0.deviceType })
        let ordered = CameraLens.allCases.filter { foundTypes.contains($0.deviceType) }
        DispatchQueue.main.async {
            self.availableLenses = ordered.isEmpty ? [.wide] : ordered
            if !self.availableLenses.contains(self.activeLens), let first = self.availableLenses.first {
                self.activeLens = first
            }
        }
    }

    func startSession() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.videoInput == nil {
                self.configureSession(for: self.activeLens)
            }
            if !self.session.isRunning {
                self.session.startRunning()
            }
            DispatchQueue.main.async {
                self.isSessionRunning = self.session.isRunning
                self.startTelemetryTimer()
            }
        }
    }

    func stopSession() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.cancelScheduledTorchTasks()
            self.liveTrailSafetyWorkItem?.cancel()
            self.liveTrailLock.lock()
            self.liveTrailSession = nil
            self.liveTrailLock.unlock()
            self.turnOffTorchImmediate()
            if self.session.isRunning {
                self.session.stopRunning()
            }
            DispatchQueue.main.async {
                self.isSessionRunning = false
                self.telemetryTimer?.invalidate()
                self.telemetryTimer = nil
            }
        }
    }

    private func configureSession(for lens: CameraLens) {
        session.beginConfiguration()
        session.sessionPreset = .photo

        if let existingInput = videoInput {
            session.removeInput(existingInput)
            videoInput = nil
        }

        let targetDevice = AVCaptureDevice.default(lens.deviceType, for: .video, position: .back)
            ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
            ?? AVCaptureDevice.default(for: .video)

        guard let device = targetDevice,
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            session.commitConfiguration()
            DispatchQueue.main.async {
                self.showStatus("Gagal mengakses lensa \(lens.rawValue)")
            }
            return
        }

        session.addInput(input)
        self.videoInput = input
        self.videoDevice = device

        if !session.outputs.contains(photoOutput) && session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
            photoOutput.maxPhotoQualityPrioritization = .balanced
        }

        // iOS 17+ low-latency capture optimizations
        if photoOutput.isResponsiveCaptureSupported {
            photoOutput.isResponsiveCaptureEnabled = true
        }
        if photoOutput.isFastCapturePrioritizationSupported {
            photoOutput.isFastCapturePrioritizationEnabled = true
        }

        if !session.outputs.contains(videoDataOutput) {
            videoDataOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            videoDataOutput.alwaysDiscardsLateVideoFrames = true
            videoDataOutput.setSampleBufferDelegate(self, queue: videoOutputQueue)
            if session.canAddOutput(videoDataOutput) {
                session.addOutput(videoDataOutput)
            }
        }

        if let videoConn = videoDataOutput.connection(with: .video) {
            if videoConn.isVideoRotationAngleSupported(90) {
                videoConn.videoRotationAngle = 90
            }
            if videoConn.isVideoStabilizationSupported {
                videoConn.preferredVideoStabilizationMode = (lens == .telephoto) ? .off : .standard
            }
        }

        if let connection = photoOutput.connection(with: .video), connection.isVideoStabilizationSupported {
            connection.preferredVideoStabilizationMode = (lens == .telephoto) ? .off : .standard
        }

        session.commitConfiguration()

        preparePhotoCapturePipeline()
        updateHardwareCapabilities(from: device, lens: lens)
        applyLiveSettingsOnSessionQueue(device: device)
    }

    /// Pre-allocates HEIF/JPEG capture buffers (both flash OFF and flash ON) upfront for lowest shutter lag.
    private func preparePhotoCapturePipeline() {
        var prepared: [AVCapturePhotoSettings] = []
        let flashModesToWarm: [AVCaptureDevice.FlashMode] = photoOutput.supportedFlashModes.contains(.on)
            ? [.off, .on]
            : [.off]

        for flash in flashModesToWarm {
            if photoOutput.availablePhotoCodecTypes.contains(.hevc) {
                let hevc = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
                hevc.photoQualityPrioritization = .speed
                hevc.flashMode = flash
                if photoOutput.isAutoRedEyeReductionSupported {
                    hevc.isAutoRedEyeReductionEnabled = false
                }
                prepared.append(hevc)
            }
            let jpeg = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
            jpeg.photoQualityPrioritization = .speed
            jpeg.flashMode = flash
            if photoOutput.isAutoRedEyeReductionSupported {
                jpeg.isAutoRedEyeReductionEnabled = false
            }
            prepared.append(jpeg)
        }
        photoOutput.setPreparedPhotoSettingsArray(prepared, completionHandler: nil)
    }

    private func preferredRawPixelFormat() -> OSType? {
        let formats = photoOutput.availableRawPhotoPixelFormatTypes
        if let bayer = formats.first(where: { AVCapturePhotoOutput.isBayerRAWPixelFormat($0) }) {
            return bayer
        }
        return formats.first
    }

    private func updateHardwareCapabilities(from device: AVCaptureDevice, lens: CameraLens) {
        let format = device.activeFormat
        let minDur = max(0.0001, CMTimeGetSeconds(format.minExposureDuration))
        let maxDur = max(minDur, CMTimeGetSeconds(format.maxExposureDuration))
        let minIso = format.minISO
        let maxIso = format.maxISO
        let manualFocusOK = device.isLockingFocusWithCustomLensPositionSupported
        let torchOK = device.hasTorch
        let rawOK = !photoOutput.availableRawPhotoPixelFormatTypes.isEmpty
        let maxZoom = min(device.activeFormat.videoMaxZoomFactor, 8.0)
        let oisActive = (lens == .wide) && photoOutput.isLensStabilizationDuringBracketedCaptureSupported

        DispatchQueue.main.async {
            self.minShutterSeconds = minDur
            self.maxShutterSeconds = maxDur
            self.minISO = minIso
            self.maxISO = maxIso
            self.supportsManualFocus = manualFocusOK
            self.supportsTorch = torchOK
            self.supportsRAW = rawOK
            self.isOISEnabled = oisActive
            self.currentZoomFactor = 1.0
            self.maxZoomFactor = max(1.0, maxZoom)

            if self.shutterSeconds < minDur || self.shutterSeconds > maxDur {
                self.shutterSeconds = min(max(self.shutterSeconds, minDur), maxDur)
            }
            if self.iso < minIso || self.iso > maxIso {
                self.iso = min(max(self.iso, minIso), maxIso)
            }
            if !manualFocusOK && self.isManualFocus {
                self.isManualFocus = false
            }
            self.updateLiveAutoISO()
        }
    }

    // MARK: - Auto ISO Calculation (Shutter Priority + Max Auto ISO Cap)
    private func computeAutoISO(
        for device: AVCaptureDevice,
        targetShutter: Double,
        evBias: Float,
        isoCapOption: AutoISOCapOption
    ) -> (iso: Float, state: AutoISOLimitState) {
        let liveDur = CMTimeGetSeconds(device.exposureDuration)
        let liveIso = Double(device.iso)
        let offset = Double(device.exposureTargetOffset)

        let hwMin = device.activeFormat.minISO
        let hwMax = device.activeFormat.maxISO
        let effectiveMax = isoCapOption.floatValue.map { max(hwMin, min($0, hwMax)) } ?? hwMax

        guard liveDur.isFinite, liveDur > 0, liveIso.isFinite, liveIso > 0 else {
            let fallback = min(max(64, hwMin), effectiveMax)
            return (fallback, .normal)
        }

        let desiredProduct = liveDur * liveIso * pow(2.0, Double(evBias) - offset)
        let rawISO = Float(desiredProduct / max(targetShutter, 0.0001))

        if rawISO < hwMin * 0.85 {
            return (hwMin, .clippedMin)
        } else if isoCapOption != .unlimited && rawISO > effectiveMax {
            return (effectiveMax, .capped)
        } else if rawISO > hwMax * 1.15 {
            return (hwMax, .clippedMax)
        } else {
            return (min(max(rawISO, hwMin), effectiveMax), .normal)
        }
    }

    private func updateLiveAutoISO() {
        guard let device = videoDevice, !isCapturing else { return }
        let result = computeAutoISO(
            for: device,
            targetShutter: shutterSeconds,
            evBias: evCompensation,
            isoCapOption: maxAutoISO
        )
        computedAutoISO = result.iso
        autoISOLimitState = result.state
    }

    // MARK: - Lens Switching & Zoom
    func switchLens(to lens: CameraLens) {
        guard !isCapturing, lens != activeLens, availableLenses.contains(lens) else { return }
        activeLens = lens
        isAEAFManualLocked = false
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.turnOffTorchImmediate()
            self.configureSession(for: lens)
            DispatchQueue.main.async {
                let rawTag = self.supportsRAW ? "RAW OK" : "No RAW"
                self.showStatus("Lensa \(lens.rawValue) (\(lens.focalLabel)) · \(rawTag)")
            }
        }
    }

    func setZoom(factor: CGFloat) {
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDevice else { return }
            let clamped = max(1.0, min(factor, min(device.activeFormat.videoMaxZoomFactor, 8.0)))
            do {
                try device.lockForConfiguration()
                device.videoZoomFactor = clamped
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.currentZoomFactor = clamped
                }
            } catch {
                // Ignore transient zoom lock errors
            }
        }
    }

    // MARK: - Live Settings Application
    func applyLiveCameraSettings() {
        let mode = exposureMode
        let bright = brightViewfinder
        let targetShutter = shutterSeconds
        let targetISO = (mode == .shutterPriority) ? computedAutoISO : iso

        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDevice, !self.isCapturing else { return }
            let lockPreviewManual = (mode != .auto) && !bright
            self.configureExposure(
                device: device,
                manual: lockPreviewManual,
                shutterSeconds: targetShutter,
                iso: targetISO,
                completion: nil
            )
        }
    }

    private func applyLiveSettingsOnSessionQueue(device: AVCaptureDevice) {
        let lockPreviewManual = (exposureMode != .auto) && !brightViewfinder
        let targetISO = (exposureMode == .shutterPriority) ? computedAutoISO : iso
        configureExposure(device: device, manual: lockPreviewManual, shutterSeconds: shutterSeconds, iso: targetISO, completion: nil)
        applyFocusOnSessionQueue(device: device)
        applyWhiteBalanceOnSessionQueue(device: device)
        if modelingLightOn {
            setTorchOnImmediate(level: torchLevel)
        }
    }

    private func configureExposure(
        device: AVCaptureDevice,
        manual: Bool,
        shutterSeconds: Double,
        iso: Float,
        completion: ((CMTime, Float) -> Void)?
    ) {
        do {
            try device.lockForConfiguration()
            if manual {
                let minDur = device.activeFormat.minExposureDuration
                let maxDur = device.activeFormat.maxExposureDuration
                let requested = CMTimeMakeWithSeconds(shutterSeconds, preferredTimescale: 1_000_000)
                let clampedDur = CMTimeClampToRange(requested, range: CMTimeRange(start: minDur, end: maxDur))
                let clampedISO = max(device.activeFormat.minISO, min(iso, device.activeFormat.maxISO))

                device.setExposureModeCustom(duration: clampedDur, iso: clampedISO) { _ in
                    completion?(clampedDur, clampedISO)
                }
                device.unlockForConfiguration()
            } else {
                if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
                device.unlockForConfiguration()
                completion?(device.exposureDuration, device.iso)
            }
        } catch {
            completion?(device.exposureDuration, device.iso)
        }
    }

    // MARK: - Focus & Tap-to-Focus
    func applyFocusSettings() {
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDevice else { return }
            self.applyFocusOnSessionQueue(device: device)
        }
    }

    private func applyFocusOnSessionQueue(device: AVCaptureDevice) {
        let manual = isManualFocus
        let position = max(0.0, min(1.0, focusLensPosition))

        do {
            try device.lockForConfiguration()
            if manual && device.isLockingFocusWithCustomLensPositionSupported {
                device.setFocusModeLocked(lensPosition: position, completionHandler: nil)
            } else if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            device.unlockForConfiguration()
        } catch {
            // Ignore focus configuration error
        }
    }

    func toggleAEAFLock() {
        guard !isCapturing else { return }
        let newState = !isAEAFManualLocked
        isAEAFManualLocked = newState

        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDevice else { return }
            do {
                try device.lockForConfiguration()
                if newState {
                    if device.isFocusModeSupported(.locked) {
                        device.focusMode = .locked
                    }
                    if device.isExposureModeSupported(.locked) && device.exposureMode != .custom {
                        device.exposureMode = .locked
                    }
                    if device.isWhiteBalanceModeSupported(.locked) {
                        var gains = device.deviceWhiteBalanceGains
                        let maxGain = device.maxWhiteBalanceGain
                        gains.redGain = max(1.0, min(gains.redGain, maxGain))
                        gains.greenGain = max(1.0, min(gains.greenGain, maxGain))
                        gains.blueGain = max(1.0, min(gains.blueGain, maxGain))
                        device.setWhiteBalanceModeLocked(with: gains, completionHandler: nil)
                    }
                } else {
                    if !self.isManualFocus && device.isFocusModeSupported(.continuousAutoFocus) {
                        device.focusMode = .continuousAutoFocus
                    }
                    if (self.exposureMode == .auto || self.brightViewfinder),
                       device.isExposureModeSupported(.continuousAutoExposure) {
                        device.exposureMode = .continuousAutoExposure
                    }
                    if !self.isManualWB && device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                        device.whiteBalanceMode = .continuousAutoWhiteBalance
                    }
                }
                device.unlockForConfiguration()
                DispatchQueue.main.async {
                    self.showStatus(newState ? "AE/AF Lock: ON (jepret instan)" : "AE/AF Lock: OFF")
                }
            } catch {
                // Ignore
            }
        }
    }

    func focusAt(devicePoint: CGPoint) {
        DispatchQueue.main.async {
            if self.isAEAFManualLocked {
                self.isAEAFManualLocked = false
            }
        }
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDevice else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported && device.isFocusModeSupported(.autoFocus) {
                    device.focusPointOfInterest = devicePoint
                    device.focusMode = .autoFocus
                    DispatchQueue.main.async {
                        self.suppressFocusApply = true
                        self.isManualFocus = false
                        self.suppressFocusApply = false
                    }
                }
                if (self.exposureMode == .auto || self.brightViewfinder),
                   device.isExposurePointOfInterestSupported,
                   device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposurePointOfInterest = devicePoint
                    device.exposureMode = .continuousAutoExposure
                }
                device.unlockForConfiguration()
            } catch {
                // Ignore
            }
        }
    }

    // MARK: - White Balance
    func applyWhiteBalanceSettings() {
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDevice else { return }
            self.applyWhiteBalanceOnSessionQueue(device: device)
        }
    }

    private func applyWhiteBalanceOnSessionQueue(device: AVCaptureDevice) {
        let manual = isManualWB
        let temp = wbTemperature
        let tint = wbTint

        do {
            try device.lockForConfiguration()
            if manual && device.isWhiteBalanceModeSupported(.locked) {
                let tempAndTint = AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: temp, tint: tint)
                var gains = device.deviceWhiteBalanceGains(for: tempAndTint)
                let maxGain = device.maxWhiteBalanceGain
                gains.redGain = max(1.0, min(gains.redGain, maxGain))
                gains.greenGain = max(1.0, min(gains.greenGain, maxGain))
                gains.blueGain = max(1.0, min(gains.blueGain, maxGain))
                device.setWhiteBalanceModeLocked(with: gains, completionHandler: nil)
            } else if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                device.whiteBalanceMode = .continuousAutoWhiteBalance
            }
            device.unlockForConfiguration()
        } catch {
            // Ignore WB errors
        }
    }

    // MARK: - Torch Helpers
    private func setModelingLight(_ on: Bool) {
        torchQueue.async { [weak self] in
            guard let self else { return }
            if on {
                self.setTorchOnImmediate(level: self.torchLevel)
            } else {
                self.turnOffTorchImmediate()
            }
        }
    }

    func testTorchPulse() {
        guard !isCapturing else { return }
        let durationMs = torchPulseMs
        let level = torchLevel
        let wasModeling = modelingLightOn

        torchQueue.async { [weak self] in
            guard let self else { return }
            self.setTorchOnImmediate(level: level)
            self.torchQueue.asyncAfter(deadline: .now() + (durationMs / 1000.0)) { [weak self] in
                guard let self else { return }
                if !wasModeling {
                    self.turnOffTorchImmediate()
                }
            }
        }
        showStatus("Test Pulse \(Int(durationMs))ms · \(Int(level * 100))%")
    }

    private func setTorchOnImmediate(level: Float) {
        guard let device = videoDevice, device.hasTorch, device.isTorchAvailable else { return }
        let clampedLevel = max(0.05, min(level, AVCaptureDevice.maxAvailableTorchLevel))
        do {
            try device.lockForConfiguration()
            try device.setTorchModeOn(level: clampedLevel)
            device.unlockForConfiguration()
        } catch {
            // Ignore transient torch lock error
        }
    }

    private func turnOffTorchImmediate() {
        guard let device = videoDevice, device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            if device.torchMode != .off {
                device.torchMode = .off
            }
            device.unlockForConfiguration()
        } catch {
            // Ignore
        }
    }

    // MARK: - Presets
    func applyPreset(_ preset: ShootingPreset) {
        exposureMode = preset.exposureMode
        shutterSeconds = min(max(preset.shutterSeconds, minShutterSeconds), maxShutterSeconds)
        iso = min(max(preset.iso, minISO), maxISO)
        evCompensation = preset.evCompensation
        maxAutoISO = preset.maxAutoISO
        flashEngine = preset.flashEngine
        torchSyncMode = preset.syncMode
        strobeBlendMode = preset.strobeBlendMode
        strobeTrailIntensity = preset.strobeTrailIntensity
        torchPulseMs = preset.pulseMs
        torchLevel = preset.torchLevel
        brightViewfinder = preset.brightViewfinder
        updateLiveAutoISO()
        applyLiveCameraSettings()
        showStatus("Preset: \(preset.name)")
    }

    // MARK: - Capture Flow
    func triggerCapture() {
        if countdownRemaining > 0 {
            cancelCountdown()
            return
        }
        guard !isCapturing else { return }

        let delaySeconds = selfTimer.rawValue
        if delaySeconds > 0 {
            runCountdown(seconds: delaySeconds)
        } else {
            executeSlowSyncCapture()
        }
    }

    private func cancelCountdown() {
        countdownWorkItem?.cancel()
        countdownWorkItem = nil
        countdownRemaining = 0
        showStatus("Timer dibatalkan")
    }

    private func runCountdown(seconds: Int) {
        countdownRemaining = seconds
        scheduleNextCountdownTick()
    }

    private func scheduleNextCountdownTick() {
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if self.countdownRemaining > 1 {
                self.countdownRemaining -= 1
                self.scheduleNextCountdownTick()
            } else {
                self.countdownRemaining = 0
                self.executeSlowSyncCapture()
            }
        }
        countdownWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: item)
    }

    private func executeSlowSyncCapture() {
        DispatchQueue.main.async {
            self.isCapturing = true
            self.captureProgress = 0.0
            switch self.flashEngine {
            case .liveTrail:
                self.capturePhaseLabel = "LIVE TRAIL ⚡"
            case .instantFreeze:
                self.capturePhaseLabel = "INSTANT FREEZE ⚡"
            case .trueStrobe:
                self.capturePhaseLabel = "TRUE STROBE · \(self.torchSyncMode.rawValue.uppercased())"
            case .torchPulse:
                self.capturePhaseLabel = "EXPOSING · \(self.torchSyncMode.rawValue.uppercased())"
            }
        }

        let engine = flashEngine
        let selectedLiveDuration = liveTrailDuration
        let selectedFreezeShutter = freezeShutter
        let selectedFreezeISO = freezeISO
        let blendMode = strobeBlendMode
        let trailIntensity = strobeTrailIntensity
        let mode = exposureMode
        let requestedShutter = shutterSeconds
        let manualISO = iso
        let evBias = evCompensation
        let isoCap = maxAutoISO
        let syncMode = torchSyncMode
        let pulseMs = torchPulseMs
        let level = torchLevel
        let offsetMs = syncOffsetMs
        let lens = activeLens
        let wasModeling = modelingLightOn
        let requestedFormat = photoFormat
        let hdrEnabled = flashHDREnabled
        let brightVF = brightViewfinder
        let deviceOrientation = UIDevice.current.orientation

        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDevice else {
                DispatchQueue.main.async { self?.isCapturing = false }
                return
            }

            self.cancelScheduledTorchTasks()
            self.measuredWillCaptureMs = nil
            self.pendingRawData = nil
            self.pendingProcessedData = nil
            self.hybridLock.lock()
            self.hybridState = nil
            self.hybridLock.unlock()

            // 1. Clamp shutter to active lens hardware range
            let minDur = device.activeFormat.minExposureDuration
            let maxDur = device.activeFormat.maxExposureDuration
            let requestedDur = CMTimeMakeWithSeconds(requestedShutter, preferredTimescale: 1_000_000)
            let clampedDur = CMTimeClampToRange(requestedDur, range: CMTimeRange(start: minDur, end: maxDur))
            let clampedShutterSec = max(0.001, CMTimeGetSeconds(clampedDur))

            // 2. Compute capped Auto ISO from clean ambient metering BEFORE locking/flashing
            let targetISO: Float
            switch mode {
            case .shutterPriority:
                let metered = self.computeAutoISO(
                    for: device,
                    targetShutter: clampedShutterSec,
                    evBias: evBias,
                    isoCapOption: isoCap
                )
                targetISO = metered.iso
                DispatchQueue.main.async {
                    self.computedAutoISO = metered.iso
                    self.autoISOLimitState = metered.state
                }
            case .manual:
                targetISO = max(device.activeFormat.minISO, min(manualISO, device.activeFormat.maxISO))
            case .auto:
                targetISO = device.iso
            }

            // 3. Branch to Live Trail (0ms lag AVCaptureVideoDataOutput GPU accumulation)
            if engine == .liveTrail {
                let manualLocked = self.isAEAFManualLocked
                let lockResult = self.lockControlsForFastShutter(
                    device: device,
                    lockExposure: false,
                    skipIfManualLocked: manualLocked
                )

                let reqFreezeDur = CMTimeMakeWithSeconds(selectedFreezeShutter.seconds, preferredTimescale: 1_000_000)
                let clampedFreezeDur = CMTimeClampToRange(reqFreezeDur, range: CMTimeRange(start: minDur, end: maxDur))
                let clampedFreezeISO = max(device.activeFormat.minISO, min(selectedFreezeISO.floatValue, device.activeFormat.maxISO))
                let isHEIF = (requestedFormat == .heif)

                let effectiveSync: TorchSyncMode = (syncMode == .continuous) ? .frontCurtain : syncMode
                let initialPhase: LiveTrailPhase = (effectiveSync == .frontCurtain) ? .waitingFrontFreeze : .accumulatingTrail

                if let videoConn = self.videoDataOutput.connection(with: .video) {
                    self.applyOrientation(to: videoConn, deviceOrientation: deviceOrientation)
                }

                let sessionState = LiveTrailSession(
                    phase: initialPhase,
                    syncMode: effectiveSync,
                    durationSeconds: selectedLiveDuration.rawValue,
                    durationLabel: selectedLiveDuration.label,
                    freezeDuration: clampedFreezeDur,
                    freezeISO: clampedFreezeISO,
                    trailShutterSeconds: clampedShutterSec,
                    trailISO: targetISO,
                    exposureMode: mode,
                    lens: lens,
                    blendMode: blendMode,
                    trailIntensity: trailIntensity,
                    isHEIF: isHEIF,
                    hdrEnabled: hdrEnabled,
                    restoreAutoExposureAfter: (mode == .auto || brightVF) && !manualLocked,
                    restoreCustomPreviewAfter: (mode != .auto && !brightVF && !manualLocked),
                    restoreAutoFocusAfter: lockResult.lockedAF,
                    restoreAutoWBAfter: lockResult.lockedAWB,
                    restoreModelingLight: wasModeling,
                    freezeReadyTime: Date().addingTimeInterval(0.055),
                    trailStartDate: Date(),
                    frameCount: 0,
                    freezeCG: nil,
                    accumulatedCG: nil
                )
                self.startLiveTrailCapture(sessionState, device: device)
                return
            }

            // 4. Determine if we're using a 2-shot Hybrid engine (Instant Freeze OR True Strobe)
            let useInstantFreeze = (engine == .instantFreeze)
                && (syncMode == .frontCurtain || syncMode == .rearCurtain)
                && device.hasTorch
            let useTrueStrobe = (engine == .trueStrobe)
                && (syncMode == .frontCurtain || syncMode == .rearCurtain)
                && self.photoOutput.supportedFlashModes.contains(.on)
            let useHybrid = useInstantFreeze || useTrueStrobe

            let manualLocked = self.isAEAFManualLocked
            let lockResult = self.lockControlsForFastShutter(
                device: device,
                lockExposure: useHybrid,
                skipIfManualLocked: manualLocked
            )

            if useHybrid {
                let isHEIF = (requestedFormat == .heif)
                if requestedFormat.includesRAW {
                    DispatchQueue.main.async {
                        self.showStatus("\(engine.rawValue) blend disimpan sebagai JPEG")
                    }
                }

                let reqFreezeDur = CMTimeMakeWithSeconds(selectedFreezeShutter.seconds, preferredTimescale: 1_000_000)
                let clampedFreezeDur = CMTimeClampToRange(reqFreezeDur, range: CMTimeRange(start: minDur, end: maxDur))
                let clampedFreezeISO = max(device.activeFormat.minISO, min(selectedFreezeISO.floatValue, device.activeFormat.maxISO))

                let isRear = (syncMode == .rearCurtain)
                let state = HybridCaptureState(
                    stage: isRear ? .trailFirst : .strobeFirst,
                    isInstantTorchFreeze: useInstantFreeze,
                    isRearCurtain: isRear,
                    exposureMode: mode,
                    freezeDuration: clampedFreezeDur,
                    freezeISO: clampedFreezeISO,
                    trailDuration: clampedDur,
                    trailSeconds: clampedShutterSec,
                    trailISO: targetISO,
                    lens: lens,
                    blendMode: blendMode,
                    trailIntensity: trailIntensity,
                    isHEIF: isHEIF,
                    hdrEnabled: hdrEnabled,
                    deviceOrientation: deviceOrientation,
                    restoreCustomPreviewAfter: (mode != .auto && !brightVF && !manualLocked),
                    restoreAutoExposureAfter: lockResult.lockedAE,
                    restoreAutoFocusAfter: lockResult.lockedAF,
                    restoreAutoWBAfter: lockResult.lockedAWB,
                    restoreModelingLight: wasModeling,
                    strobeUniqueID: nil,
                    trailUniqueID: nil,
                    secondShotLaunched: false,
                    completedShotsCount: 0,
                    strobeData: nil,
                    trailData: nil
                )
                self.startHybridCapture(state: state, device: device)
                return
            }

            // Standard 1-shot Torch Pulse / Hold / Off capture flow
            let rawPixelFormat = requestedFormat.includesRAW ? self.preferredRawPixelFormat() : nil
            let effectiveFormat: PhotoFormatOption
            if requestedFormat.includesRAW && rawPixelFormat == nil {
                effectiveFormat = .jpeg
                DispatchQueue.main.async {
                    self.showStatus("Lensa \(lens.rawValue) tidak dukung RAW → disimpan JPEG")
                }
            } else {
                effectiveFormat = requestedFormat
            }

            let effectiveSec = (mode == .auto)
                ? max(0.001, CMTimeGetSeconds(device.exposureDuration))
                : clampedShutterSec

            let useBracket = (mode != .auto) && self.photoOutput.maxBracketedCapturePhotoCount >= 1
            let shouldDropBrightVF = (mode != .auto) && brightVF && !manualLocked

            let context = CaptureContext(
                exposureMode: mode,
                effectiveShutterSeconds: effectiveSec,
                effectiveISO: targetISO,
                lens: lens,
                syncMode: syncMode,
                pulseMs: pulseMs,
                torchLevel: level,
                offsetMs: offsetMs,
                effectiveFormat: effectiveFormat,
                wasBracketCapture: useBracket,
                hdrEnabled: hdrEnabled,
                restoreAutoExposureAfterCapture: shouldDropBrightVF || lockResult.lockedAE,
                restoreAutoFocusAfterCapture: lockResult.lockedAF,
                restoreAutoWBAfterCapture: lockResult.lockedAWB,
                restoreModelingLight: wasModeling
            )

            let launchCapture: () -> Void = { [weak self] in
                guard let self else { return }

                self.activeCaptureContext = context

                let settings: AVCapturePhotoSettings
                if useBracket {
                    settings = self.makeManualBracketSettings(
                        format: effectiveFormat,
                        rawPixelFormat: rawPixelFormat,
                        duration: clampedDur,
                        iso: targetISO,
                        lens: lens
                    )
                } else {
                    settings = self.makeStandardPhotoSettings(
                        format: effectiveFormat,
                        rawPixelFormat: rawPixelFormat,
                        manual: mode != .auto,
                        lens: lens
                    )
                }

                if let connection = self.photoOutput.connection(with: .video) {
                    self.applyOrientation(to: connection, deviceOrientation: deviceOrientation)
                    if connection.isVideoStabilizationSupported {
                        connection.preferredVideoStabilizationMode = (lens == .telephoto) ? .off : .standard
                    }
                }

                self.fireCaptureWithTimedTorch(settings: settings, context: context)
            }

            if shouldDropBrightVF {
                let quickCustomSec = min(clampedShutterSec, 0.1)
                self.configureExposure(
                    device: device,
                    manual: true,
                    shutterSeconds: quickCustomSec,
                    iso: targetISO
                ) { _, _ in
                    self.sessionQueue.async {
                        launchCapture()
                    }
                }
            } else if useBracket || mode == .auto {
                launchCapture()
            } else {
                self.configureExposure(
                    device: device,
                    manual: true,
                    shutterSeconds: clampedShutterSec,
                    iso: targetISO
                ) { _, _ in
                    self.sessionQueue.async {
                        launchCapture()
                    }
                }
            }
        }
    }

    /// Locks AF, AWB, and (optionally) AE instantaneously on shutter press when autoLockOnShutter is enabled.
    private func lockControlsForFastShutter(
        device: AVCaptureDevice,
        lockExposure: Bool,
        skipIfManualLocked: Bool
    ) -> (lockedAF: Bool, lockedAE: Bool, lockedAWB: Bool) {
        guard autoLockOnShutter && !skipIfManualLocked else { return (false, false, false) }
        var lockedAF = false
        var lockedAE = false
        var lockedAWB = false

        do {
            try device.lockForConfiguration()

            if !isManualFocus && device.focusMode != .locked {
                if device.isLockingFocusWithCustomLensPositionSupported {
                    device.setFocusModeLocked(lensPosition: device.lensPosition, completionHandler: nil)
                    lockedAF = true
                } else if device.isFocusModeSupported(.locked) {
                    device.focusMode = .locked
                    lockedAF = true
                }
            }

            if !isManualWB && device.whiteBalanceMode != .locked && device.isWhiteBalanceModeSupported(.locked) {
                var gains = device.deviceWhiteBalanceGains
                let maxGain = device.maxWhiteBalanceGain
                gains.redGain = max(1.0, min(gains.redGain, maxGain))
                gains.greenGain = max(1.0, min(gains.greenGain, maxGain))
                gains.blueGain = max(1.0, min(gains.blueGain, maxGain))
                device.setWhiteBalanceModeLocked(with: gains, completionHandler: nil)
                lockedAWB = true
            }

            if lockExposure && device.exposureMode == .continuousAutoExposure && device.isExposureModeSupported(.locked) {
                device.exposureMode = .locked
                lockedAE = true
            }

            device.unlockForConfiguration()
        } catch {
            // Ignore transient lock error
        }

        return (lockedAF, lockedAE, lockedAWB)
    }

    private func restoreLockedControlsAfterCapture(
        restoreAF: Bool,
        restoreAE: Bool,
        restoreAWB: Bool,
        restoreCustomExposure: Bool
    ) {
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoDevice, !self.isAEAFManualLocked else { return }

            if restoreCustomExposure {
                self.configureExposure(
                    device: device,
                    manual: true,
                    shutterSeconds: self.shutterSeconds,
                    iso: (self.exposureMode == .shutterPriority) ? self.computedAutoISO : self.iso,
                    completion: nil
                )
            }

            do {
                try device.lockForConfiguration()
                if restoreAF && !self.isManualFocus && device.isFocusModeSupported(.continuousAutoFocus) {
                    device.focusMode = .continuousAutoFocus
                }
                if restoreAE && !restoreCustomExposure && device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }
                if restoreAWB && !self.isManualWB && device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                    device.whiteBalanceMode = .continuousAutoWhiteBalance
                }
                device.unlockForConfiguration()
            } catch {
                // Ignore
            }
        }
    }

    // MARK: - Live Trail Engine (0ms Lag Real-Time Video Stream Accumulation)
    private func startLiveTrailCapture(_ state: LiveTrailSession, device: AVCaptureDevice) {
        liveTrailSafetyWorkItem?.cancel()

        if state.phase == .waitingFrontFreeze {
            // Turn LED Torch ON 100% + set fast freeze exposure so the very first captured frame is razor-sharp!
            configureExposure(
                device: device,
                manual: true,
                shutterSeconds: CMTimeGetSeconds(state.freezeDuration),
                iso: state.freezeISO,
                completion: nil
            )
            setTorchOnImmediate(level: AVCaptureDevice.maxAvailableTorchLevel)
            DispatchQueue.main.async {
                self.capturePhaseLabel = "LIVE FREEZE ⚡"
            }
        } else {
            if state.restoreModelingLight {
                turnOffTorchImmediate()
            }
            applyLiveTrailAmbientExposure(state: state, device: device)
            DispatchQueue.main.async {
                self.capturePhaseLabel = "LIVE TRAIL (\(state.durationLabel))..."
            }
            startCaptureProgress(duration: state.durationSeconds)
        }

        liveTrailLock.lock()
        liveTrailSession = state
        liveTrailLock.unlock()

        // Safety cutoff so capture can never hang if frames pause
        let safety = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.liveTrailLock.lock()
            let stuck = self.liveTrailSession
            self.liveTrailSession = nil
            self.liveTrailLock.unlock()
            if let stuck {
                self.finalizeLiveTrailCapture(stuck)
            }
        }
        liveTrailSafetyWorkItem = safety
        DispatchQueue.main.asyncAfter(deadline: .now() + state.durationSeconds + 2.5, execute: safety)
    }

    private func applyLiveTrailAmbientExposure(state: LiveTrailSession, device: AVCaptureDevice) {
        // Keep video stream flowing smoothly at 15-30fps during live trail accumulation
        if state.exposureMode == .auto {
            configureExposure(device: device, manual: false, shutterSeconds: 0, iso: 0, completion: nil)
        } else {
            let smoothFrameSec = min(state.trailShutterSeconds, 1.0 / 18.0)
            configureExposure(device: device, manual: true, shutterSeconds: smoothFrameSec, iso: state.trailISO, completion: nil)
        }
    }

    private func finalizeLiveTrailCapture(_ lt: LiveTrailSession) {
        liveTrailSafetyWorkItem?.cancel()
        liveTrailSafetyWorkItem = nil
        stopCaptureProgress()

        torchQueue.async { [weak self] in
            guard let self else { return }
            if lt.restoreModelingLight {
                self.setTorchOnImmediate(level: self.torchLevel)
            } else {
                self.turnOffTorchImmediate()
            }
        }

        restoreLockedControlsAfterCapture(
            restoreAF: lt.restoreAutoFocusAfter,
            restoreAE: lt.restoreAutoExposureAfter,
            restoreAWB: lt.restoreAutoWBAfter,
            restoreCustomExposure: lt.restoreCustomPreviewAfter
        )

        DispatchQueue.main.async {
            self.capturePhaseLabel = "SAVING LIVE TRAIL..."
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let rearFreeze: CGImage? = (lt.syncMode == .rearCurtain) ? lt.freezeCG : nil
            let finalData = PhotoPostProcessor.finalizeLiveTrail(
                trailCG: lt.accumulatedCG,
                freezeCG: rearFreeze,
                blendMode: lt.blendMode,
                trailIntensity: lt.trailIntensity,
                isHEIF: lt.isHEIF,
                hdrEnabled: lt.hdrEnabled
            )

            if let finalData {
                if let previewImage = UIImage(data: finalData) {
                    let syncLabel = lt.syncMode == .off ? "Live \(lt.durationLabel)" : "Live \(lt.syncMode.rawValue) \(lt.durationLabel)"
                    let fmtLabel = "\(lt.blendMode.rawValue)\(lt.hdrEnabled ? " · HDR" : "")"
                    let shot = CapturedShotInfo(
                        image: previewImage,
                        shutterText: lt.durationLabel,
                        isoText: "ISO \(Int(lt.trailISO.rounded()))",
                        lensText: lt.lens.rawValue,
                        syncText: syncLabel,
                        formatText: fmtLabel,
                        timingText: "0ms Live",
                        timestamp: Date()
                    )
                    DispatchQueue.main.async {
                        self.lastShot = shot
                        self.sessionShots.insert(shot, at: 0)
                        if self.sessionShots.count > 50 {
                            self.sessionShots.removeLast()
                        }
                    }
                }

                self.saveCapturedResources(
                    rawData: nil,
                    processedData: finalData,
                    format: lt.isHEIF ? .heif : .jpeg
                )
            }

            DispatchQueue.main.async {
                self.liveTrailPreviewImage = nil
                self.isCapturing = false
                self.capturePhaseLabel = ""
            }
        }
    }

    // MARK: - 2-Shot Hybrid True Hardware Strobe + Slow Shutter Trail
    private func startHybridCapture(state: HybridCaptureState, device: AVCaptureDevice) {
        if state.restoreModelingLight {
            turnOffTorchImmediate()
        }
        hybridLock.lock()
        hybridState = state
        hybridLock.unlock()
        activeCaptureContext = nil

        if state.stage == .strobeFirst {
            if state.isInstantTorchFreeze {
                fireHybridInstantFreezeShot(state: state)
            } else {
                ensureFlashReadyExposureThenFireStrobe(state: state, device: device)
            }
        } else {
            fireHybridTrailShot(state: state)
        }
    }

    /// 0ms pre-flash razor-sharp freeze shot: turns LED Torch ON 100% (55ms ramp so brightness is 100% full),
    /// snaps 1/125s–1/250s fast bracket, then turns LED off in didFinishCaptureFor before Shot 2 Slow Trail.
    private func fireHybridInstantFreezeShot(state: HybridCaptureState) {
        DispatchQueue.main.async {
            self.capturePhaseLabel = "INSTANT FREEZE ⚡"
        }

        setTorchOnImmediate(level: AVCaptureDevice.maxAvailableTorchLevel)

        let safety = DispatchWorkItem { [weak self] in
            self?.turnOffTorchImmediate()
        }
        torchQueue.async { self.torchSafetyWorkItem = safety }
        torchQueue.asyncAfter(deadline: .now() + 1.0, execute: safety)

        sessionQueue.asyncAfter(deadline: .now() + 0.055) { [weak self] in
            guard let self else { return }

            let settings: AVCapturePhotoSettings
            if self.photoOutput.maxBracketedCapturePhotoCount >= 1 {
                settings = self.makeManualBracketSettings(
                    format: state.isHEIF ? .heif : .jpeg,
                    rawPixelFormat: nil,
                    duration: state.freezeDuration,
                    iso: state.freezeISO,
                    lens: state.lens
                )
            } else {
                settings = self.makeStandardPhotoSettings(
                    format: state.isHEIF ? .heif : .jpeg,
                    rawPixelFormat: nil,
                    manual: true,
                    lens: state.lens
                )
            }

            if let connection = self.photoOutput.connection(with: .video) {
                self.applyOrientation(to: connection, deviceOrientation: state.deviceOrientation)
                if connection.isVideoStabilizationSupported {
                    connection.preferredVideoStabilizationMode = (state.lens == .telephoto) ? .off : .standard
                }
            }

            self.hybridLock.lock()
            self.hybridState?.strobeUniqueID = settings.uniqueID
            self.hybridLock.unlock()

            self.captureLaunchDate = Date()
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    private func ensureFlashReadyExposureThenFireStrobe(state: HybridCaptureState, device: AVCaptureDevice) {
        DispatchQueue.main.async {
            self.capturePhaseLabel = "TRUE STROBE FLASH ⚡"
        }

        // Apple allows flashMode = .on in .locked or .continuousAutoExposure (ONLY .custom disables flash!)
        if device.exposureMode == .custom && device.isExposureModeSupported(.continuousAutoExposure) {
            do {
                try device.lockForConfiguration()
                device.exposureMode = .continuousAutoExposure
                device.unlockForConfiguration()
            } catch {
                // Proceed anyway
            }
            sessionQueue.asyncAfter(deadline: .now() + 0.035) { [weak self] in
                self?.fireHybridStrobeShot(state: state)
            }
        } else {
            fireHybridStrobeShot(state: state)
        }
    }

    private func fireHybridStrobeShot(state: HybridCaptureState) {
        turnOffTorchImmediate()

        let settings: AVCapturePhotoSettings
        if state.isHEIF && photoOutput.availablePhotoCodecTypes.contains(.hevc) {
            settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
        } else {
            settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
        }

        if photoOutput.supportedFlashModes.contains(.on) {
            settings.flashMode = .on
        }
        if photoOutput.isAutoRedEyeReductionSupported {
            settings.isAutoRedEyeReductionEnabled = false
        }
        settings.photoQualityPrioritization = .speed

        if let connection = photoOutput.connection(with: .video) {
            applyOrientation(to: connection, deviceOrientation: state.deviceOrientation)
            if connection.isVideoStabilizationSupported {
                connection.preferredVideoStabilizationMode = (state.lens == .telephoto) ? .off : .standard
            }
        }

        hybridLock.lock()
        hybridState?.strobeUniqueID = settings.uniqueID
        hybridLock.unlock()

        captureLaunchDate = Date()
        photoOutput.capturePhoto(with: settings, delegate: self)
    }

    private func fireHybridTrailShot(state: HybridCaptureState) {
        DispatchQueue.main.async {
            self.capturePhaseLabel = "SLOW TRAIL (\(ShutterFormatter.format(state.trailSeconds)))..."
        }
        turnOffTorchImmediate()

        let settings: AVCapturePhotoSettings
        if photoOutput.maxBracketedCapturePhotoCount >= 1 {
            settings = makeManualBracketSettings(
                format: state.isHEIF ? .heif : .jpeg,
                rawPixelFormat: nil,
                duration: state.trailDuration,
                iso: state.trailISO,
                lens: state.lens
            )
        } else {
            settings = makeStandardPhotoSettings(
                format: state.isHEIF ? .heif : .jpeg,
                rawPixelFormat: nil,
                manual: true,
                lens: state.lens
            )
        }

        if let connection = photoOutput.connection(with: .video) {
            applyOrientation(to: connection, deviceOrientation: state.deviceOrientation)
            if connection.isVideoStabilizationSupported {
                connection.preferredVideoStabilizationMode = (state.lens == .telephoto) ? .off : .standard
            }
        }

        hybridLock.lock()
        hybridState?.trailUniqueID = settings.uniqueID
        hybridLock.unlock()

        captureLaunchDate = Date()
        photoOutput.capturePhoto(with: settings, delegate: self)
        startCaptureProgress(duration: state.trailSeconds + (calibratedPipelineLeadMs / 1000.0))
    }

    private func finishHybridCapture(_ hybrid: HybridCaptureState) {
        stopCaptureProgress()

        torchQueue.async { [weak self] in
            guard let self else { return }
            if hybrid.restoreModelingLight {
                self.setTorchOnImmediate(level: self.torchLevel)
            } else {
                self.turnOffTorchImmediate()
            }
        }

        restoreLockedControlsAfterCapture(
            restoreAF: hybrid.restoreAutoFocusAfter,
            restoreAE: hybrid.restoreAutoExposureAfter,
            restoreAWB: hybrid.restoreAutoWBAfter,
            restoreCustomExposure: hybrid.restoreCustomPreviewAfter
        )

        DispatchQueue.main.async {
            self.capturePhaseLabel = "BLENDING..."
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }

            let finalData: Data?
            if let strobeBytes = hybrid.strobeData, let trailBytes = hybrid.trailData {
                finalData = PhotoPostProcessor.blendStrobeAndTrail(
                    strobeData: strobeBytes,
                    trailData: trailBytes,
                    blendMode: hybrid.blendMode,
                    trailIntensity: hybrid.trailIntensity,
                    isHEIF: hybrid.isHEIF,
                    hdrEnabled: hybrid.hdrEnabled
                ) ?? strobeBytes
            } else {
                finalData = hybrid.strobeData ?? hybrid.trailData
            }

            if let finalData {
                if let previewImage = UIImage(data: finalData) {
                    let shutterText = ShutterFormatter.format(hybrid.trailSeconds)
                    let isoPrefix = (hybrid.exposureMode == .shutterPriority) ? "A-ISO" : "ISO"
                    let isoText = "\(isoPrefix) \(Int(hybrid.trailISO.rounded()))"
                    let engineName = hybrid.isInstantTorchFreeze ? "Instant" : "Strobe"
                    let syncLabel = hybrid.isRearCurtain ? "\(engineName) Rear" : "\(engineName) Front"
                    let fmtLabel = "\(hybrid.blendMode.rawValue)\(hybrid.hdrEnabled ? " · HDR" : "")"

                    let shot = CapturedShotInfo(
                        image: previewImage,
                        shutterText: shutterText,
                        isoText: isoText,
                        lensText: hybrid.lens.rawValue,
                        syncText: syncLabel,
                        formatText: fmtLabel,
                        timingText: "2-Shot",
                        timestamp: Date()
                    )

                    DispatchQueue.main.async {
                        self.lastShot = shot
                        self.sessionShots.insert(shot, at: 0)
                        if self.sessionShots.count > 50 {
                            self.sessionShots.removeLast()
                        }
                    }
                }

                self.saveCapturedResources(
                    rawData: nil,
                    processedData: finalData,
                    format: hybrid.isHEIF ? .heif : .jpeg
                )
            }

            DispatchQueue.main.async {
                self.isCapturing = false
                self.capturePhaseLabel = ""
            }
        }
    }

    private func makeManualBracketSettings(
        format: PhotoFormatOption,
        rawPixelFormat: OSType?,
        duration: CMTime,
        iso: Float,
        lens: CameraLens
    ) -> AVCapturePhotoBracketSettings {
        let manualExposure = AVCaptureManualExposureBracketedStillImageSettings.manualExposureSettings(
            exposureDuration: duration,
            iso: iso
        )

        let rawType: OSType
        let processedFormat: [String: Any]?

        switch format {
        case .raw:
            rawType = rawPixelFormat ?? 0
            processedFormat = rawPixelFormat != nil ? nil : [AVVideoCodecKey: AVVideoCodecType.jpeg]
        case .rawPlusJpeg:
            rawType = rawPixelFormat ?? 0
            processedFormat = [AVVideoCodecKey: AVVideoCodecType.jpeg]
        case .heif:
            rawType = 0
            if photoOutput.availablePhotoCodecTypes.contains(.hevc) {
                processedFormat = [AVVideoCodecKey: AVVideoCodecType.hevc]
            } else {
                processedFormat = [AVVideoCodecKey: AVVideoCodecType.jpeg]
            }
        case .jpeg:
            rawType = 0
            processedFormat = [AVVideoCodecKey: AVVideoCodecType.jpeg]
        }

        let bracketSettings = AVCapturePhotoBracketSettings(
            rawPixelFormatType: rawType,
            processedFormat: processedFormat,
            bracketedSettings: [manualExposure]
        )

        if photoOutput.isLensStabilizationDuringBracketedCaptureSupported {
            bracketSettings.isLensStabilizationEnabled = (lens != .telephoto)
        }

        return bracketSettings
    }

    private func makeStandardPhotoSettings(
        format: PhotoFormatOption,
        rawPixelFormat: OSType?,
        manual: Bool,
        lens: CameraLens
    ) -> AVCapturePhotoSettings {
        let settings: AVCapturePhotoSettings

        switch format {
        case .raw:
            if let rawType = rawPixelFormat {
                settings = AVCapturePhotoSettings(rawPixelFormatType: rawType)
            } else {
                settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
            }
        case .rawPlusJpeg:
            if let rawType = rawPixelFormat {
                settings = AVCapturePhotoSettings(
                    rawPixelFormatType: rawType,
                    processedFormat: [AVVideoCodecKey: AVVideoCodecType.jpeg]
                )
            } else {
                settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
            }
        case .heif:
            if photoOutput.availablePhotoCodecTypes.contains(.hevc) {
                settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
            } else {
                settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
            }
        case .jpeg:
            settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
        }

        settings.flashMode = .off

        if format.includesRAW || manual || lens == .telephoto {
            settings.photoQualityPrioritization = .speed
        } else {
            settings.photoQualityPrioritization = .balanced
        }

        return settings
    }

    private func cancelScheduledTorchTasks() {
        torchQueue.sync {
            self.torchStartWorkItem?.cancel()
            self.torchStartWorkItem = nil
            self.torchStopWorkItem?.cancel()
            self.torchStopWorkItem = nil
            self.torchSafetyWorkItem?.cancel()
            self.torchSafetyWorkItem = nil
        }
    }

    private func fireCaptureWithTimedTorch(settings: AVCapturePhotoSettings, context: CaptureContext) {
        let ledRampSec: Double = 0.030
        let pipelineLeadMs: Double = calibratedPipelineLeadMs

        switch context.syncMode {
        case .off:
            if context.restoreModelingLight {
                turnOffTorchImmediate()
            }
            captureLaunchDate = Date()
            photoOutput.capturePhoto(with: settings, delegate: self)
            startCaptureProgress(duration: context.effectiveShutterSeconds + (pipelineLeadMs / 1000.0))

        case .continuous:
            setTorchOnImmediate(level: context.torchLevel)
            sessionQueue.asyncAfter(deadline: .now() + ledRampSec) { [weak self] in
                guard let self else { return }
                self.captureLaunchDate = Date()
                self.photoOutput.capturePhoto(with: settings, delegate: self)
                self.startCaptureProgress(duration: context.effectiveShutterSeconds + (pipelineLeadMs / 1000.0))
            }
            let safety = DispatchWorkItem { [weak self] in
                self?.turnOffTorchImmediate()
            }
            torchQueue.async { self.torchSafetyWorkItem = safety }
            torchQueue.asyncAfter(deadline: .now() + context.effectiveShutterSeconds + 1.2, execute: safety)

        case .frontCurtain:
            setTorchOnImmediate(level: context.torchLevel)
            let cutoffSec = max(0.05, (pipelineLeadMs + context.pulseMs + context.offsetMs) / 1000.0)

            sessionQueue.asyncAfter(deadline: .now() + ledRampSec) { [weak self] in
                guard let self else { return }
                self.captureLaunchDate = Date()
                self.photoOutput.capturePhoto(with: settings, delegate: self)
                self.startCaptureProgress(duration: context.effectiveShutterSeconds + (pipelineLeadMs / 1000.0))

                let stopItem = DispatchWorkItem { [weak self] in
                    self?.turnOffTorchImmediate()
                }
                self.torchQueue.async { self.torchStopWorkItem = stopItem }
                self.torchQueue.asyncAfter(deadline: .now() + cutoffSec, execute: stopItem)
            }

            let safety = DispatchWorkItem { [weak self] in
                self?.turnOffTorchImmediate()
            }
            torchQueue.async { self.torchSafetyWorkItem = safety }
            torchQueue.asyncAfter(deadline: .now() + ledRampSec + cutoffSec + 0.6, execute: safety)

        case .rearCurtain:
            if context.restoreModelingLight {
                turnOffTorchImmediate()
            }

            let totalMs = context.effectiveShutterSeconds * 1000.0
            let pulseMs = min(context.pulseMs, max(25.0, totalMs))
            let fireDelayMs = max(0.0, pipelineLeadMs + totalMs - pulseMs - 30.0 + context.offsetMs)
            let fireDelaySec = fireDelayMs / 1000.0
            let onDurationSec = (pulseMs + 30.0) / 1000.0

            captureLaunchDate = Date()
            photoOutput.capturePhoto(with: settings, delegate: self)
            startCaptureProgress(duration: context.effectiveShutterSeconds + (pipelineLeadMs / 1000.0))

            let startItem = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.setTorchOnImmediate(level: context.torchLevel)
                let stopItem = DispatchWorkItem { [weak self] in
                    self?.turnOffTorchImmediate()
                }
                self.torchStopWorkItem = stopItem
                self.torchQueue.asyncAfter(deadline: .now() + onDurationSec, execute: stopItem)
            }
            torchQueue.async { self.torchStartWorkItem = startItem }
            torchQueue.asyncAfter(deadline: .now() + fireDelaySec, execute: startItem)

            let safety = DispatchWorkItem { [weak self] in
                self?.turnOffTorchImmediate()
            }
            torchQueue.async { self.torchSafetyWorkItem = safety }
            torchQueue.asyncAfter(deadline: .now() + fireDelaySec + onDurationSec + 0.6, execute: safety)
        }
    }

    private func applyOrientation(to connection: AVCaptureConnection, deviceOrientation: UIDeviceOrientation) {
        let angle: CGFloat
        switch deviceOrientation {
        case .landscapeLeft: angle = 0
        case .landscapeRight: angle = 180
        case .portraitUpsideDown: angle = 270
        default: angle = 90
        }
        if connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }
    }

    // MARK: - Progress & Telemetry Timers
    private func startCaptureProgress(duration: Double) {
        DispatchQueue.main.async {
            self.progressTimer?.invalidate()
            guard duration >= 0.12 else {
                self.captureProgress = 1.0
                return
            }
            let startDate = Date()
            self.captureProgress = 0.02
            self.progressTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] timer in
                guard let self else {
                    timer.invalidate()
                    return
                }
                let elapsed = Date().timeIntervalSince(startDate)
                let fraction = min(1.0, elapsed / duration)
                self.captureProgress = fraction
                if fraction >= 1.0 {
                    timer.invalidate()
                }
            }
        }
    }

    private func stopCaptureProgress() {
        DispatchQueue.main.async {
            self.progressTimer?.invalidate()
            self.progressTimer = nil
            self.captureProgress = 0.0
        }
    }

    private func startTelemetryTimer() {
        telemetryTimer?.invalidate()
        telemetryTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self, let device = self.videoDevice, !self.isCapturing else { return }
            let dur = CMTimeGetSeconds(device.exposureDuration)
            let isoVal = device.iso
            if dur.isFinite && dur > 0 {
                self.liveShutterSeconds = dur
                self.liveISO = isoVal
                self.updateLiveAutoISO()
            }
        }
    }

    func showStatus(_ message: String) {
        DispatchQueue.main.async {
            self.statusClearWorkItem?.cancel()
            self.statusMessage = message
            let item = DispatchWorkItem { [weak self] in
                withAnimation(.easeOut(duration: 0.25)) {
                    self?.statusMessage = nil
                }
            }
            self.statusClearWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: item)
        }
    }

    // MARK: - Save HEIF / JPEG / RAW (.dng) / RAW+JPG to Photos
    private func saveCapturedResources(
        rawData: Data?,
        processedData: Data?,
        format: PhotoFormatOption
    ) {
        guard rawData != nil || processedData != nil else { return }

        PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async {
                    self?.showStatus("Izin Galeri ditolak — foto tidak tersimpan")
                }
                return
            }

            let tempDir = FileManager.default.temporaryDirectory
            let baseID = UUID().uuidString
            var dngURL: URL?
            var jpgURL: URL?

            do {
                if let rawData {
                    let url = tempDir.appendingPathComponent("\(baseID).dng")
                    try rawData.write(to: url, options: .atomic)
                    dngURL = url
                }
                if let processedData, dngURL != nil {
                    let ext = (format == .heif) ? "heic" : "jpg"
                    let url = tempDir.appendingPathComponent("\(baseID).\(ext)")
                    try processedData.write(to: url, options: .atomic)
                    jpgURL = url
                }
            } catch {
                DispatchQueue.main.async {
                    self?.showStatus("Gagal menyiapkan file: \(error.localizedDescription)")
                }
                return
            }

            PHPhotoLibrary.shared().performChanges({
                let request = PHAssetCreationRequest.forAsset()

                if let jpgURL, let dngURL {
                    // Paired RAW + JPEG asset (shows RAW badge in Photos & Lightroom)
                    let primaryOpts = PHAssetResourceCreationOptions()
                    primaryOpts.shouldMoveFile = true
                    request.addResource(with: .photo, fileURL: jpgURL, options: primaryOpts)

                    let rawOpts = PHAssetResourceCreationOptions()
                    rawOpts.shouldMoveFile = true
                    request.addResource(with: .alternatePhoto, fileURL: dngURL, options: rawOpts)
                } else if let dngURL {
                    // Pure 12-bit Bayer DNG RAW
                    let rawOpts = PHAssetResourceCreationOptions()
                    rawOpts.shouldMoveFile = true
                    request.addResource(with: .photo, fileURL: dngURL, options: rawOpts)
                } else if let processedData {
                    request.addResource(with: .photo, data: processedData, options: nil)
                }
            }) { [weak self] success, error in
                // Clean up temp files if move didn't consume them
                if let dngURL { try? FileManager.default.removeItem(at: dngURL) }
                if let jpgURL { try? FileManager.default.removeItem(at: jpgURL) }

                DispatchQueue.main.async {
                    if success {
                        switch (rawData != nil, processedData != nil) {
                        case (true, true): self?.showStatus("RAW + JPEG tersimpan ke Galeri")
                        case (true, false): self?.showStatus("RAW (DNG) tersimpan ke Galeri")
                        default: self?.showStatus("Tersimpan ke Galeri")
                        }
                    } else {
                        self?.showStatus("Gagal simpan: \(error?.localizedDescription ?? "Unknown")")
                    }
                }
            }
        }
    }
}

// MARK: - AVCapturePhotoCaptureDelegate
extension CameraManager: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, willCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) {
        if let start = captureLaunchDate {
            measuredWillCaptureMs = Int((Date().timeIntervalSince(start) * 1000.0).rounded())
        }
    }

    /// Fires the moment physical exposure ends (150-250ms BEFORE image processing finishes!) —
    /// immediately overlaps Shot 2 in True Strobe Hybrid mode for tighter freeze-to-trail continuity.
    /// Fires the moment physical exposure ends — overlaps Shot 2 ONLY for True Strobe (1 standard + 1 bracket).
    /// Instant Freeze uses 2 consecutive manual brackets, so Shot 2 runs in didFinishCaptureFor so iOS never rejects it.
    func photoOutput(_ output: AVCapturePhotoOutput, didCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) {
        var nextToLaunch: (HybridStage, HybridCaptureState)?

        hybridLock.lock()
        if var hybrid = hybridState, !hybrid.isInstantTorchFreeze, !hybrid.secondShotLaunched {
            if hybrid.stage == .strobeFirst && resolvedSettings.uniqueID == hybrid.strobeUniqueID {
                hybrid.secondShotLaunched = true
                hybrid.stage = .trailSecond
                hybridState = hybrid
                nextToLaunch = (.trailSecond, hybrid)
            } else if hybrid.stage == .trailFirst && resolvedSettings.uniqueID == hybrid.trailUniqueID {
                hybrid.secondShotLaunched = true
                hybrid.stage = .strobeSecond
                hybridState = hybrid
                nextToLaunch = (.strobeSecond, hybrid)
            }
        }
        hybridLock.unlock()

        if let (nextStage, snapshot) = nextToLaunch {
            if nextStage == .trailSecond {
                sessionQueue.async { [weak self] in
                    self?.fireHybridTrailShot(state: snapshot)
                }
            } else if nextStage == .strobeSecond {
                stopCaptureProgress()
                sessionQueue.async { [weak self] in
                    guard let self, let device = self.videoDevice else { return }
                    self.ensureFlashReadyExposureThenFireStrobe(state: snapshot, device: device)
                }
            }
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error {
            showStatus("Gagal memproses foto: \(error.localizedDescription)")
            return
        }
        guard let rawBytes = photo.fileDataRepresentation() else {
            showStatus("Data foto kosong")
            return
        }

        // Route 2-shot Hybrid True Strobe + Slow Trail frames safely by uniqueID
        hybridLock.lock()
        if var hybrid = hybridState {
            let uid = photo.resolvedSettings.uniqueID
            if uid == hybrid.strobeUniqueID {
                hybrid.strobeData = rawBytes
            } else if uid == hybrid.trailUniqueID {
                hybrid.trailData = rawBytes
            } else {
                // Fallback by current stage
                switch hybrid.stage {
                case .strobeFirst, .strobeSecond: hybrid.strobeData = rawBytes
                case .trailFirst, .trailSecond: hybrid.trailData = rawBytes
                }
            }
            hybridState = hybrid
            hybridLock.unlock()
            return
        }
        hybridLock.unlock()

        let ctx = activeCaptureContext

        if photo.isRawPhoto {
            pendingRawData = rawBytes

            // For RAW-only mode, build preview thumbnail directly from DNG data
            if ctx?.effectiveFormat == .raw, let previewImage = UIImage(data: rawBytes) {
                publishLastShot(image: previewImage, context: ctx, formatLabel: "RAW DNG")
            }
        } else {
            let isHEIF = (ctx?.effectiveFormat == .heif)
            let finalBytes = PhotoPostProcessor.process(
                data: rawBytes,
                isHEIF: isHEIF,
                wasBracketCapture: ctx?.wasBracketCapture ?? false,
                hdrEnabled: ctx?.hdrEnabled ?? false
            )
            pendingProcessedData = finalBytes

            if let previewImage = UIImage(data: finalBytes) {
                let fmtText: String
                if ctx?.effectiveFormat == .rawPlusJpeg {
                    fmtText = (ctx?.hdrEnabled == true) ? "RAW+JPG · HDR" : "RAW+JPG"
                } else {
                    let base = isHEIF ? "HEIF" : "JPEG"
                    fmtText = (ctx?.hdrEnabled == true) ? "\(base) · HDR" : base
                }
                publishLastShot(image: previewImage, context: ctx, formatLabel: fmtText)
            }
        }
    }

    private func publishLastShot(image: UIImage, context ctx: CaptureContext?, formatLabel: String) {
        let shutterText = ShutterFormatter.format(ctx?.effectiveShutterSeconds ?? shutterSeconds)
        let isoPrefix = (ctx?.exposureMode == .shutterPriority) ? "A-ISO" : "ISO"
        let isoText = "\(isoPrefix) \(Int((ctx?.effectiveISO ?? iso).rounded()))"
        let lensText = ctx?.lens.rawValue ?? activeLens.rawValue
        let syncText: String
        if let mode = ctx?.syncMode {
            syncText = mode == .off ? "No Flash" : "\(mode.rawValue) \(Int(ctx?.pulseMs ?? torchPulseMs))ms"
        } else {
            syncText = torchSyncMode.rawValue
        }
        let timingText = measuredWillCaptureMs.map { "\($0)ms" } ?? "-"

        let shot = CapturedShotInfo(
            image: image,
            shutterText: shutterText,
            isoText: isoText,
            lensText: lensText,
            syncText: syncText,
            formatText: formatLabel,
            timingText: timingText,
            timestamp: Date()
        )

        DispatchQueue.main.async {
            self.lastShot = shot
            self.sessionShots.insert(shot, at: 0)
            if self.sessionShots.count > 50 {
                self.sessionShots.removeLast()
            }
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        // Handle 2-shot Hybrid True Strobe completion (with overlapped Shot 2 support)
        var hybridToFinish: HybridCaptureState?
        var hybridAbort: HybridCaptureState?
        var hybridFallbackNext: (HybridStage, HybridCaptureState)?
        var handledByHybrid = false

        hybridLock.lock()
        if var hybrid = hybridState {
            handledByHybrid = true
            if error != nil && !hybrid.secondShotLaunched {
                hybridAbort = hybrid
                hybridState = nil
            } else {
                hybrid.completedShotsCount += 1
                if !hybrid.secondShotLaunched {
                    // Fallback if didCapturePhotoFor didn't fire before didFinishCaptureFor
                    hybrid.secondShotLaunched = true
                    if hybrid.stage == .strobeFirst {
                        hybrid.stage = .trailSecond
                        hybridState = hybrid
                        hybridFallbackNext = (.trailSecond, hybrid)
                    } else if hybrid.stage == .trailFirst {
                        hybrid.stage = .strobeSecond
                        hybridState = hybrid
                        hybridFallbackNext = (.strobeSecond, hybrid)
                    } else {
                        hybridToFinish = hybrid
                        hybridState = nil
                    }
                } else if hybrid.completedShotsCount >= 2 {
                    hybridToFinish = hybrid
                    hybridState = nil
                } else {
                    hybridState = hybrid
                }
            }
        }
        hybridLock.unlock()

        if handledByHybrid {
            if let aborted = hybridAbort {
                stopCaptureProgress()
                restoreLockedControlsAfterCapture(
                    restoreAF: aborted.restoreAutoFocusAfter,
                    restoreAE: aborted.restoreAutoExposureAfter,
                    restoreAWB: aborted.restoreAutoWBAfter,
                    restoreCustomExposure: aborted.restoreCustomPreviewAfter
                )
                showStatus("True Strobe error: \(error?.localizedDescription ?? "Unknown")")
                DispatchQueue.main.async {
                    self.isCapturing = false
                    self.capturePhaseLabel = ""
                }
            } else if let (nextStage, snapshot) = hybridFallbackNext {
                if nextStage == .trailSecond {
                    // For Instant Freeze, cut LED torch cleanly and wait 25ms so LED is completely dark before Slow Trail opens
                    if snapshot.isInstantTorchFreeze {
                        cancelScheduledTorchTasks()
                        turnOffTorchImmediate()
                        sessionQueue.asyncAfter(deadline: .now() + 0.025) { [weak self] in
                            self?.fireHybridTrailShot(state: snapshot)
                        }
                    } else {
                        sessionQueue.async { [weak self] in
                            self?.fireHybridTrailShot(state: snapshot)
                        }
                    }
                } else if nextStage == .strobeSecond {
                    stopCaptureProgress()
                    sessionQueue.async { [weak self] in
                        guard let self, let device = self.videoDevice else { return }
                        if snapshot.isInstantTorchFreeze {
                            self.fireHybridInstantFreezeShot(state: snapshot)
                        } else {
                            self.ensureFlashReadyExposureThenFireStrobe(state: snapshot, device: device)
                        }
                    }
                }
            } else if let finished = hybridToFinish {
                if finished.isInstantTorchFreeze {
                    cancelScheduledTorchTasks()
                    turnOffTorchImmediate()
                }
                finishHybridCapture(finished)
            }
            return
        }

        let ctx = activeCaptureContext
        let rawData = pendingRawData
        let processedData = pendingProcessedData

        activeCaptureContext = nil
        pendingRawData = nil
        pendingProcessedData = nil
        captureLaunchDate = nil
        cancelScheduledTorchTasks()
        stopCaptureProgress()

        torchQueue.async { [weak self] in
            guard let self else { return }
            if ctx?.restoreModelingLight == true {
                self.setTorchOnImmediate(level: self.torchLevel)
            } else {
                self.turnOffTorchImmediate()
            }
        }

        if let ctx {
            restoreLockedControlsAfterCapture(
                restoreAF: ctx.restoreAutoFocusAfterCapture,
                restoreAE: ctx.restoreAutoExposureAfterCapture,
                restoreAWB: ctx.restoreAutoWBAfterCapture,
                restoreCustomExposure: false
            )
        }

        if error == nil {
            saveCapturedResources(
                rawData: rawData,
                processedData: processedData,
                format: ctx?.effectiveFormat ?? photoFormat
            )
        } else if let error {
            showStatus("Capture error: \(error.localizedDescription)")
        }

        DispatchQueue.main.async {
            self.isCapturing = false
            self.capturePhaseLabel = ""
        }
    }
}

// MARK: - AVCaptureVideoDataOutputSampleBufferDelegate (Live Trail Engine)
extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        liveTrailLock.lock()
        guard var lt = liveTrailSession else {
            liveTrailLock.unlock()
            return
        }
        liveTrailLock.unlock()

        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        switch lt.phase {
        case .waitingFrontFreeze:
            guard Date() >= lt.freezeReadyTime else { return }
            let freezeCG = PhotoPostProcessor.makeCGImage(from: pixelBuffer)
            lt.freezeCG = freezeCG
            lt.accumulatedCG = freezeCG
            lt.frameCount = 1
            lt.phase = .accumulatingTrail
            lt.trailStartDate = Date()

            liveTrailLock.lock()
            if liveTrailSession != nil {
                liveTrailSession = lt
            }
            liveTrailLock.unlock()

            // Immediately turn off LED torch & switch to smooth trail exposure with 0ms gap
            turnOffTorchImmediate()
            sessionQueue.async { [weak self] in
                guard let self, let device = self.videoDevice else { return }
                self.applyLiveTrailAmbientExposure(state: lt, device: device)
            }

            if let freezeCG {
                let preview = UIImage(cgImage: freezeCG)
                DispatchQueue.main.async {
                    self.liveTrailPreviewImage = preview
                    self.capturePhaseLabel = "LIVE TRAIL (\(lt.durationLabel))..."
                }
            } else {
                DispatchQueue.main.async {
                    self.capturePhaseLabel = "LIVE TRAIL (\(lt.durationLabel))..."
                }
            }
            startCaptureProgress(duration: lt.durationSeconds)

        case .accumulatingTrail:
            if let updated = PhotoPostProcessor.accumulateLiveFrame(
                accumulated: lt.accumulatedCG,
                incoming: pixelBuffer,
                blendMode: lt.blendMode,
                trailIntensity: lt.trailIntensity,
                frameCount: lt.frameCount
            ) {
                lt.accumulatedCG = updated
            }
            lt.frameCount += 1

            if let acc = lt.accumulatedCG, lt.frameCount == 1 || lt.frameCount % 2 == 0 {
                let preview = UIImage(cgImage: acc)
                DispatchQueue.main.async {
                    self.liveTrailPreviewImage = preview
                }
            }

            if Date().timeIntervalSince(lt.trailStartDate) >= lt.durationSeconds {
                if lt.syncMode == .rearCurtain {
                    lt.phase = .waitingRearFreeze
                    lt.freezeReadyTime = Date().addingTimeInterval(0.055)

                    liveTrailLock.lock()
                    if liveTrailSession != nil {
                        liveTrailSession = lt
                    }
                    liveTrailLock.unlock()

                    setTorchOnImmediate(level: AVCaptureDevice.maxAvailableTorchLevel)
                    sessionQueue.async { [weak self] in
                        guard let self, let device = self.videoDevice else { return }
                        self.configureExposure(
                            device: device,
                            manual: true,
                            shutterSeconds: CMTimeGetSeconds(lt.freezeDuration),
                            iso: lt.freezeISO,
                            completion: nil
                        )
                    }
                    DispatchQueue.main.async {
                        self.capturePhaseLabel = "REAR FREEZE ⚡"
                    }
                } else {
                    lt.phase = .finishing
                    liveTrailLock.lock()
                    liveTrailSession = nil
                    liveTrailLock.unlock()
                    finalizeLiveTrailCapture(lt)
                }
            } else {
                liveTrailLock.lock()
                if liveTrailSession != nil {
                    liveTrailSession = lt
                }
                liveTrailLock.unlock()
            }

        case .waitingRearFreeze:
            guard Date() >= lt.freezeReadyTime else { return }
            lt.freezeCG = PhotoPostProcessor.makeCGImage(from: pixelBuffer)
            turnOffTorchImmediate()
            lt.phase = .finishing

            liveTrailLock.lock()
            liveTrailSession = nil
            liveTrailLock.unlock()

            finalizeLiveTrailCapture(lt)

        case .finishing:
            return
        }
    }
}
