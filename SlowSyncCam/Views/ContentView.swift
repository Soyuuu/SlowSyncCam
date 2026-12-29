import SwiftUI

struct ContentView: View {
    @StateObject private var camera = CameraManager()
    @State private var selectedTab: ControlTab? = .shutter
    @State private var showPresetsSheet = false
    @State private var showPhotoPreview = false
    @State private var focusIndicatorPoint: CGPoint?
    @State private var baseZoomFactor: CGFloat = 1.0
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if camera.isAuthorized {
                mainCameraLayout
            } else {
                permissionView
            }
        }
        .onAppear {
            camera.checkPermissionsAndStart()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active && camera.isAuthorized {
                camera.startSession()
            } else if newPhase == .background {
                camera.stopSession()
            }
        }
        .sheet(isPresented: $showPresetsSheet) {
            PresetsSheetView(camera: camera)
        }
        .sheet(isPresented: $showPhotoPreview) {
            PhotoPreviewSheet(sessionShots: camera.sessionShots)
                .onDisappear {
                    camera.loadLatestLibraryThumbnail()
                }
        }
    }

    // MARK: - Main Camera Layout
    private var mainCameraLayout: some View {
        VStack(spacing: 8) {
            topHUD

            // 4:3 Native Photo Viewfinder
            ZStack {
                CameraPreviewView(
                    session: camera.session,
                    isVolumeShutterEnabled: camera.isAuthorized && !showPresetsSheet && !showPhotoPreview,
                    onTapToFocus: { devicePoint, viewPoint in
                        camera.focusAt(devicePoint: devicePoint)
                        showFocusReticle(at: viewPoint)
                    },
                    onPinchZoom: { scale in
                        camera.setZoom(factor: baseZoomFactor * scale)
                    },
                    onPinchEnded: {
                        baseZoomFactor = camera.currentZoomFactor
                    },
                    onVolumeDownShutter: {
                        camera.triggerCapture()
                    }
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                if let liveImg = camera.liveTrailPreviewImage {
                    Image(uiImage: liveImg)
                        .resizable()
                        .scaledToFill()
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .allowsHitTesting(false)
                }

                if camera.showGrid {
                    RuleOfThirdsGrid()
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                if let point = focusIndicatorPoint {
                    FocusReticleView(point: point)
                }

                VStack {
                    if camera.isCapturing {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color.red)
                                .frame(width: 8, height: 8)
                            Text(camera.capturePhaseLabel.isEmpty
                                 ? "EXPOSING · \(camera.torchSyncMode.rawValue.uppercased())"
                                 : camera.capturePhaseLabel)
                                .font(.caption2.monospacedDigit().weight(.bold))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.75))
                        .clipShape(Capsule())
                        .padding(.top, 10)
                    } else if let msg = camera.statusMessage {
                        Text(msg)
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.black.opacity(0.72))
                            .clipShape(Capsule())
                            .padding(.top, 10)
                            .transition(.opacity)
                    }

                    Spacer()

                    if let tab = selectedTab {
                        ControlPanelView(camera: camera, activeTab: tab) {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                selectedTab = nil
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.bottom, 6)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }

                    lensSwitcherBar
                        .padding(.bottom, 10)
                }

                if camera.countdownRemaining > 0 {
                    Text("\(camera.countdownRemaining)")
                        .font(.system(size: 96, weight: .bold, design: .rounded))
                        .foregroundColor(.yellow)
                        .shadow(color: .black.opacity(0.75), radius: 10)
                }
            }
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .layoutPriority(1)

            parameterTabBar

            shutterDeck
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 6)
    }

    // MARK: - Top HUD
    private var topHUD: some View {
        HStack(spacing: 5) {
            HStack(spacing: 5) {
                Text(camera.exposureMode.rawValue)
                    .font(.caption2.weight(.black))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(modeBadgeColor)
                    .foregroundColor(camera.exposureMode == .auto ? .white : .black)
                    .clipShape(RoundedRectangle(cornerRadius: 4))

                Text(ShutterFormatter.format(camera.exposureMode == .auto ? camera.liveShutterSeconds : camera.shutterSeconds))
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundColor(.white)

                Text(hudISOText)
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundColor(camera.exposureMode == .shutterPriority ? .cyan : .white.opacity(0.8))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.1))
            .clipShape(Capsule())

            Spacer()

            // Flash HDR Toggle (Highlight Protection)
            Button {
                camera.flashHDREnabled.toggle()
                camera.showStatus(camera.flashHDREnabled ? "Flash HDR: ON (tahan highlight)" : "Flash HDR: OFF")
            } label: {
                Text("HDR")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(camera.flashHDREnabled ? .black : .white.opacity(0.75))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 5)
                    .background(camera.flashHDREnabled ? Color.yellow : Color.white.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .opacity(camera.photoFormat == .raw ? 0.45 : 1.0)

            // Format Cycle: HEIF -> JPEG -> RAW -> RAW+
            Button {
                let all = PhotoFormatOption.allCases
                if let idx = all.firstIndex(of: camera.photoFormat) {
                    let next = all[(idx + 1) % all.count]
                    camera.photoFormat = next
                    if next.includesRAW && !camera.supportsRAW {
                        camera.showStatus("\(next.descriptionLabel) (0.5× fallback JPEG)")
                    } else {
                        camera.showStatus("Format: \(next.descriptionLabel)")
                    }
                }
            } label: {
                Text(camera.photoFormat.rawValue)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(camera.photoFormat.includesRAW ? .black : .white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 5)
                    .background(camera.photoFormat.includesRAW ? Color.cyan : Color.white.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }

            Button {
                let all = SelfTimerOption.allCases
                if let idx = all.firstIndex(of: camera.selfTimer) {
                    camera.selfTimer = all[(idx + 1) % all.count]
                    camera.showStatus("Timer: \(camera.selfTimer.label)")
                }
            } label: {
                HStack(spacing: 2) {
                    Image(systemName: "timer")
                        .font(.caption)
                    if camera.selfTimer != .off {
                        Text(camera.selfTimer.label)
                            .font(.system(size: 10, weight: .bold))
                    }
                }
                .foregroundColor(camera.selfTimer == .off ? .white.opacity(0.8) : .yellow)
                .padding(.horizontal, 6)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }

            Button {
                camera.showGrid.toggle()
            } label: {
                Image(systemName: "grid")
                    .font(.caption)
                    .foregroundColor(camera.showGrid ? .yellow : .white.opacity(0.75))
                    .padding(5)
                    .background(Color.white.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }

            Button {
                showPresetsSheet = true
            } label: {
                Image(systemName: "sparkles")
                    .font(.caption.weight(.bold))
                    .foregroundColor(.yellow)
                    .padding(5)
                    .background(Color.yellow.opacity(0.18))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 2)
    }

    private var modeBadgeColor: Color {
        switch camera.exposureMode {
        case .auto: return Color.white.opacity(0.22)
        case .shutterPriority: return .cyan
        case .manual: return .yellow
        }
    }

    private var hudISOText: String {
        switch camera.exposureMode {
        case .auto:
            return "ISO \(Int(camera.liveISO.rounded()))"
        case .shutterPriority:
            return "A·\(Int(camera.computedAutoISO.rounded()))"
        case .manual:
            return "ISO \(Int(camera.iso.rounded()))"
        }
    }

    // MARK: - Lens Switcher + Quick AE/AF Lock
    private var lensSwitcherBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                ForEach(camera.availableLenses) { lens in
                    let isSelected = camera.activeLens == lens
                    Button {
                        baseZoomFactor = 1.0
                        camera.switchLens(to: lens)
                    } label: {
                        Text(isSelected && camera.currentZoomFactor > 1.05
                             ? String(format: "%.1f×", camera.currentZoomFactor)
                             : lens.rawValue)
                            .font(.caption2.monospacedDigit().weight(.bold))
                            .frame(minWidth: 34, minHeight: 28)
                            .padding(.horizontal, 4)
                            .background(isSelected ? Color.yellow : Color.black.opacity(0.55))
                            .foregroundColor(isSelected ? .black : .white)
                            .clipShape(Capsule())
                    }
                    .disabled(camera.isCapturing)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(Color.black.opacity(0.45))
            .clipShape(Capsule())

            Button {
                camera.toggleAEAFLock()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: camera.isAEAFManualLocked ? "lock.fill" : "lock.open")
                        .font(.system(size: 10, weight: .bold))
                    Text("AE/AF")
                        .font(.system(size: 10, weight: .bold))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 7)
                .background(camera.isAEAFManualLocked ? Color.yellow : Color.black.opacity(0.5))
                .foregroundColor(camera.isAEAFManualLocked ? .black : .white.opacity(0.9))
                .clipShape(Capsule())
            }
            .disabled(camera.isCapturing)

            Button {
                camera.autoLockOnShutter.toggle()
                camera.showStatus(camera.autoLockOnShutter
                    ? "Auto-Lock (AF/AE/WB) saat jepret: ON"
                    : "Auto-Lock saat jepret: OFF")
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: camera.autoLockOnShutter ? "bolt.badge.a.fill" : "bolt.slash")
                        .font(.system(size: 10, weight: .bold))
                    Text("AutoLock")
                        .font(.system(size: 10, weight: .bold))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 7)
                .background(camera.autoLockOnShutter ? Color.mint.opacity(0.9) : Color.black.opacity(0.5))
                .foregroundColor(camera.autoLockOnShutter ? .black : .white.opacity(0.75))
                .clipShape(Capsule())
            }
            .disabled(camera.isCapturing)
        }
    }

    // MARK: - Parameter Tab Strip
    private var parameterTabBar: some View {
        HStack(spacing: 6) {
            ForEach(ControlTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        selectedTab = isSelected ? nil : tab
                    }
                } label: {
                    VStack(spacing: 2) {
                        Text(tab.rawValue)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(isSelected ? .black : .yellow)
                        Text(valueSummary(for: tab))
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundColor(isSelected ? .black : .white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(isSelected ? Color.yellow : Color.white.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
    }

    private func valueSummary(for tab: ControlTab) -> String {
        switch tab {
        case .shutter:
            return camera.exposureMode == .auto ? "Auto" : ShutterFormatter.format(camera.shutterSeconds)
        case .iso:
            switch camera.exposureMode {
            case .auto: return "Auto"
            case .shutterPriority: return "A·\(Int(camera.computedAutoISO.rounded()))"
            case .manual: return "\(Int(camera.iso.rounded()))"
            }
        case .flash:
            switch camera.flashEngine {
            case .liveTrail:
                return "Live·\(camera.liveTrailDuration.label)"
            case .instantFreeze:
                switch camera.torchSyncMode {
                case .off: return "Off"
                case .frontCurtain: return "⚡Inst·F"
                case .rearCurtain: return "⚡Inst·R"
                case .continuous: return "Hold"
                }
            case .trueStrobe:
                switch camera.torchSyncMode {
                case .off: return "Off"
                case .frontCurtain: return "⚡Front"
                case .rearCurtain: return "⚡Rear"
                case .continuous: return "Hold"
                }
            case .torchPulse:
                switch camera.torchSyncMode {
                case .off: return "Off"
                case .continuous: return "Hold"
                case .frontCurtain: return "F·\(Int(camera.torchPulseMs))"
                case .rearCurtain: return "R·\(Int(camera.torchPulseMs))"
                }
            }
        case .focus:
            if !camera.supportsManualFocus { return "Fix" }
            return camera.isManualFocus ? String(format: "%.2f", camera.focusLensPosition) : "AF"
        case .wb:
            return camera.isManualWB ? "\(Int(camera.wbTemperature / 100))00K" : "AWB"
        }
    }

    // MARK: - Shutter Deck
    private var shutterDeck: some View {
        HStack {
            Button {
                showPhotoPreview = true
            } label: {
                Group {
                    if let shot = camera.lastShot {
                        Image(uiImage: shot.image)
                            .resizable()
                            .scaledToFill()
                    } else if let thumb = camera.latestLibraryThumbnail {
                        Image(uiImage: thumb)
                            .resizable()
                            .scaledToFill()
                    } else {
                        ZStack {
                            Color.white.opacity(0.1)
                            Image(systemName: "photo.on.rectangle")
                                .foregroundColor(.white.opacity(0.55))
                        }
                    }
                }
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.white.opacity(0.25), lineWidth: 1)
                )
            }

            Spacer()

            Button {
                camera.triggerCapture()
            } label: {
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.35), lineWidth: 4)
                        .frame(width: 76, height: 76)

                    if camera.isCapturing {
                        Circle()
                            .trim(from: 0, to: max(0.05, camera.captureProgress))
                            .stroke(Color.yellow, style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                            .frame(width: 76, height: 76)
                            .rotationEffect(.degrees(-90))
                    }

                    if camera.countdownRemaining > 0 {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.red)
                            .frame(width: 28, height: 28)
                    } else {
                        Circle()
                            .fill(camera.isCapturing ? Color.red : Color.white)
                            .frame(width: camera.isCapturing ? 54 : 62, height: camera.isCapturing ? 54 : 62)
                            .animation(.easeInOut(duration: 0.15), value: camera.isCapturing)
                    }
                }
            }
            .disabled(camera.isCapturing)

            Spacer()

            Button {
                let modes: [TorchSyncMode] = camera.flashEngine != .torchPulse
                    ? [.frontCurtain, .rearCurtain, .off]
                    : TorchSyncMode.allCases
                if let idx = modes.firstIndex(of: camera.torchSyncMode) {
                    camera.torchSyncMode = modes[(idx + 1) % modes.count]
                } else {
                    camera.torchSyncMode = .frontCurtain
                }
                camera.showStatus("\(camera.flashEngine.rawValue): \(camera.torchSyncMode.rawValue)")
            } label: {
                let activeColor: Color = {
                    switch camera.flashEngine {
                    case .liveTrail: return .mint
                    case .instantFreeze: return .green
                    case .trueStrobe: return .cyan
                    case .torchPulse: return .yellow
                    }
                }()
                let activeIcon: String = {
                    guard camera.torchSyncMode != .off else {
                        return camera.flashEngine == .liveTrail ? "hurricane" : camera.torchSyncMode.iconName
                    }
                    switch camera.flashEngine {
                    case .liveTrail: return "hurricane"
                    case .instantFreeze: return "bolt.circle.fill"
                    case .trueStrobe: return "bolt.shield.fill"
                    case .torchPulse: return camera.torchSyncMode.iconName
                    }
                }()
                VStack(spacing: 3) {
                    Image(systemName: activeIcon)
                        .font(.system(size: 18, weight: .semibold))
                    Text(camera.flashEngine == .liveTrail ? "Live" : camera.torchSyncMode.rawValue)
                        .font(.system(size: 10, weight: .bold))
                }
                .foregroundColor((camera.torchSyncMode == .off && camera.flashEngine != .liveTrail) ? .white.opacity(0.65) : activeColor)
                .frame(width: 52, height: 52)
                .background((camera.torchSyncMode == .off && camera.flashEngine != .liveTrail) ? Color.white.opacity(0.1) : activeColor.opacity(0.16))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 2)
    }

    // MARK: - Permission View
    private var permissionView: some View {
        VStack(spacing: 16) {
            Image(systemName: "camera.aperture")
                .font(.system(size: 56))
                .foregroundColor(.yellow)

            Text("SlowSync Cam")
                .font(.title2.weight(.bold))
                .foregroundColor(.white)

            Text(camera.permissionError ?? "Membutuhkan izin akses kamera untuk memotret slow shutter dengan torch pulse.")
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.75))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            Button("Buka Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(.yellow)
            .foregroundColor(.black)
        }
    }

    private func showFocusReticle(at point: CGPoint) {
        withAnimation(.easeOut(duration: 0.12)) {
            focusIndicatorPoint = point
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            withAnimation(.easeOut(duration: 0.25)) {
                if focusIndicatorPoint == point {
                    focusIndicatorPoint = nil
                }
            }
        }
    }
}
