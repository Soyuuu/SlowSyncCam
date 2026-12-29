import SwiftUI

struct ControlPanelView: View {
    @ObservedObject var camera: CameraManager
    let activeTab: ControlTab
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(tabTitle)
                    .font(.caption.weight(.bold))
                    .foregroundColor(.yellow)
                    .tracking(0.8)

                Spacer()

                Button(action: onClose) {
                    Image(systemName: "chevron.down.circle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(.white.opacity(0.7))
                }
            }

            switch activeTab {
            case .shutter:
                shutterControls
            case .iso:
                isoControls
            case .flash:
                flashControls
            case .focus:
                focusControls
            case .wb:
                whiteBalanceControls
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.black.opacity(0.84))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.white.opacity(0.14), lineWidth: 1)
                )
        )
    }

    private var tabTitle: String {
        switch activeTab {
        case .shutter: return "SHUTTER SPEED"
        case .iso: return "ISO & AUTO ISO (S)"
        case .flash: return camera.flashEngine.fullLabel
        case .focus: return "MANUAL FOCUS"
        case .wb: return "WHITE BALANCE"
        }
    }

    private var exposureModeBar: some View {
        HStack(spacing: 5) {
            ForEach(ExposureControlMode.allCases) { mode in
                modeTogglePill(title: mode.label, isActive: camera.exposureMode == mode) {
                    camera.exposureMode = mode
                }
            }
        }
    }

    // MARK: - Shutter Controls
    private var shutterControls: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                exposureModeBar

                Spacer()

                Button {
                    camera.brightViewfinder.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: camera.brightViewfinder ? "eye.fill" : "eye.slash")
                            .font(.caption2)
                        Text(camera.brightViewfinder ? "Bright" : "WYSIWYG")
                            .font(.caption2.weight(.semibold))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(camera.brightViewfinder ? Color.yellow.opacity(0.22) : Color.white.opacity(0.12))
                    .foregroundColor(camera.brightViewfinder ? .yellow : .white.opacity(0.85))
                    .clipShape(Capsule())
                }
                .disabled(camera.exposureMode == .auto)
                .opacity(camera.exposureMode == .auto ? 0.45 : 1)
            }

            if camera.exposureMode != .auto {
                VStack(spacing: 6) {
                    HStack {
                        Text(ShutterFormatter.format(camera.shutterSeconds))
                            .font(.system(.title3, design: .monospaced).weight(.bold))
                            .foregroundColor(.white)

                        if camera.exposureMode == .shutterPriority {
                            Text("· A-ISO \(Int(camera.computedAutoISO.rounded()))")
                                .font(.caption.monospacedDigit().weight(.bold))
                                .foregroundColor(.cyan)
                            if camera.autoISOLimitState == .clippedMin {
                                Text("OVER")
                                    .font(.system(size: 9, weight: .black))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(Color.orange)
                                    .foregroundColor(.black)
                                    .clipShape(Capsule())
                            }
                        }

                        Spacer()

                        Text("Max \(ShutterFormatter.format(camera.maxShutterSeconds))")
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.white.opacity(0.55))
                    }

                    Slider(value: shutterLogBinding, in: 0...1)
                        .tint(.yellow)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(validShutterPresets, id: \.self) { sec in
                                let isSelected = abs(camera.shutterSeconds - sec) / max(sec, 0.001) < 0.06
                                Button {
                                    camera.shutterSeconds = sec
                                } label: {
                                    Text(ShutterFormatter.format(sec))
                                        .font(.caption2.monospacedDigit().weight(.semibold))
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 5)
                                        .background(isSelected ? Color.yellow : Color.white.opacity(0.12))
                                        .foregroundColor(isSelected ? .black : .white)
                                        .clipShape(Capsule())
                                }
                            }
                        }
                    }
                }
            } else {
                Text("Mode AUTO aktif — pilih AUTO ISO untuk kunci shutter manual + ISO otomatis, atau MANUAL untuk kontrol penuh.")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.65))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var validShutterPresets: [Double] {
        var list = ShutterFormatter.quickPresets.filter {
            $0 >= camera.minShutterSeconds * 0.95 && $0 <= camera.maxShutterSeconds * 1.05
        }.map { min(max($0, camera.minShutterSeconds), camera.maxShutterSeconds) }

        if let last = list.last, abs(last - camera.maxShutterSeconds) > 0.05 {
            list.append(camera.maxShutterSeconds)
        }
        return list
    }

    private var shutterLogBinding: Binding<Double> {
        Binding<Double>(
            get: {
                let minLog = log10(max(camera.minShutterSeconds, 0.0001))
                let maxLog = log10(max(camera.maxShutterSeconds, camera.minShutterSeconds + 0.0001))
                let currentLog = log10(max(camera.shutterSeconds, 0.0001))
                guard maxLog > minLog else { return 0.5 }
                return min(1, max(0, (currentLog - minLog) / (maxLog - minLog)))
            },
            set: { normalized in
                let minLog = log10(max(camera.minShutterSeconds, 0.0001))
                let maxLog = log10(max(camera.maxShutterSeconds, camera.minShutterSeconds + 0.0001))
                let sec = pow(10.0, minLog + normalized * (maxLog - minLog))
                camera.shutterSeconds = min(max(sec, camera.minShutterSeconds), camera.maxShutterSeconds)
            }
        )
    }

    // MARK: - ISO & Auto ISO Controls
    private var isoControls: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                exposureModeBar
                Spacer()
                if camera.exposureMode == .shutterPriority {
                    Text("A-ISO \(Int(camera.computedAutoISO.rounded()))")
                        .font(.system(.subheadline, design: .monospaced).weight(.bold))
                        .foregroundColor(.cyan)
                } else if camera.exposureMode == .manual {
                    Text("ISO \(Int(camera.iso.rounded()))")
                        .font(.system(.subheadline, design: .monospaced).weight(.bold))
                        .foregroundColor(.white)
                }
            }

            switch camera.exposureMode {
            case .shutterPriority:
                VStack(spacing: 8) {
                    // Max Auto ISO Cap (prevents dark rooms from blowing out flash shots!)
                    HStack(spacing: 5) {
                        Text("Max ISO")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(.white.opacity(0.75))

                        ForEach(AutoISOCapOption.allCases) { cap in
                            let isSelected = camera.maxAutoISO == cap
                            Button {
                                camera.maxAutoISO = cap
                            } label: {
                                Text(cap.label)
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 4)
                                    .background(isSelected ? Color.yellow : Color.white.opacity(0.12))
                                    .foregroundColor(isSelected ? .black : .white)
                                    .clipShape(Capsule())
                            }
                        }
                    }

                    HStack {
                        Text("EV Bias")
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.75))

                        if camera.autoISOLimitState == .clippedMin {
                            Text("OVER (min ISO)")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(.orange)
                        } else if camera.autoISOLimitState == .capped {
                            Text("CAP \(camera.maxAutoISO.label) (aman flash)")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(.yellow)
                        } else if camera.autoISOLimitState == .clippedMax {
                            Text("UNDER (max ISO)")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(.red)
                        }

                        Spacer()

                        Button {
                            camera.evCompensation = -0.7
                        } label: {
                            Text(String(format: "%+.1f EV", camera.evCompensation))
                                .font(.caption2.monospacedDigit().weight(.bold))
                                .foregroundColor(.cyan)
                        }
                    }

                    Slider(value: $camera.evCompensation, in: -2.0...2.0, step: 0.1)
                        .tint(.cyan)

                    HStack(spacing: 6) {
                        evQuickButton("-1.3", val: -1.3)
                        evQuickButton("-0.7", val: -0.7)
                        evQuickButton("0.0", val: 0.0)
                        evQuickButton("+0.7", val: 0.7)
                    }
                }

            case .manual:
                Slider(value: isoLogBinding, in: 0...1)
                    .tint(.yellow)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(validISOPresets, id: \.self) { value in
                            let isSelected = abs(camera.iso - value) < max(5, value * 0.08)
                            Button {
                                camera.iso = value
                            } label: {
                                Text("\(Int(value))")
                                    .font(.caption2.monospacedDigit().weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(isSelected ? Color.yellow : Color.white.opacity(0.12))
                                    .foregroundColor(isSelected ? .black : .white)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                }

            case .auto:
                Text("Mode AUTO aktif (live: ISO \(Int(camera.liveISO.rounded()))). Pilih AUTO ISO untuk slow shutter manual dengan ISO otomatis.")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.65))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func evQuickButton(_ label: String, val: Float) -> some View {
        let isSelected = abs(camera.evCompensation - val) < 0.06
        return Button {
            camera.evCompensation = val
        } label: {
            Text("\(label) EV")
                .font(.caption2.monospacedDigit().weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(isSelected ? Color.cyan : Color.white.opacity(0.12))
                .foregroundColor(isSelected ? .black : .white)
                .clipShape(Capsule())
        }
    }

    private var validISOPresets: [Float] {
        let base: [Float] = [32, 50, 64, 100, 200, 400, 800, 1600]
        var result: [Float] = [camera.minISO.rounded()]
        for v in base where v > camera.minISO + 4 && v <= camera.maxISO {
            result.append(v)
        }
        return result
    }

    private var isoLogBinding: Binding<Double> {
        Binding<Double>(
            get: {
                let minLog = log10(Double(max(camera.minISO, 1)))
                let maxLog = log10(Double(max(camera.maxISO, camera.minISO + 1)))
                let curLog = log10(Double(max(camera.iso, 1)))
                guard maxLog > minLog else { return 0 }
                return min(1, max(0, (curLog - minLog) / (maxLog - minLog)))
            },
            set: { norm in
                let minLog = log10(Double(max(camera.minISO, 1)))
                let maxLog = log10(Double(max(camera.maxISO, camera.minISO + 1)))
                let val = Float(pow(10.0, minLog + norm * (maxLog - minLog)))
                camera.iso = min(max(val, camera.minISO), camera.maxISO)
            }
        )
    }

    // MARK: - Flash / Instant Freeze, True Strobe & Torch Pulse Controls
    private var flashControls: some View {
        VStack(spacing: 8) {
            // 4-Way Engine Switch: Live Trail | Instant | Strobe | Torch
            HStack(spacing: 4) {
                ForEach(FlashEngine.allCases) { engine in
                    let isSelected = camera.flashEngine == engine
                    Button {
                        camera.flashEngine = engine
                        if engine != .torchPulse && camera.torchSyncMode == .continuous {
                            camera.torchSyncMode = .frontCurtain
                        }
                    } label: {
                        HStack(spacing: 2) {
                            Image(systemName: engineIcon(engine))
                                .font(.system(size: 9, weight: .bold))
                            Text(engine.rawValue)
                                .font(.system(size: 10, weight: .bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(isSelected ? engineColor(engine) : Color.white.opacity(0.12))
                        .foregroundColor(isSelected ? .black : .white)
                        .clipShape(Capsule())
                    }
                }
            }

            switch camera.flashEngine {
            case .liveTrail:
                liveTrailControls
            case .instantFreeze:
                hybridControls(isInstantFreeze: true)
            case .trueStrobe:
                hybridControls(isInstantFreeze: false)
            case .torchPulse:
                torchPulseControls
            }
        }
    }

    private func engineIcon(_ engine: FlashEngine) -> String {
        switch engine {
        case .liveTrail: return "hurricane"
        case .instantFreeze: return "bolt.circle.fill"
        case .trueStrobe: return "bolt.shield.fill"
        case .torchPulse: return "flashlight.on.fill"
        }
    }

    private func engineColor(_ engine: FlashEngine) -> Color {
        switch engine {
        case .liveTrail: return .mint
        case .instantFreeze: return .green
        case .trueStrobe: return .cyan
        case .torchPulse: return .yellow
        }
    }

    private var liveTrailControls: some View {
        VStack(spacing: 8) {
            // Sync Order: Front (Freeze -> Live Trail), Rear (Live Trail -> Freeze), Off (Pure Live Trail)
            HStack(spacing: 6) {
                ForEach([TorchSyncMode.frontCurtain, .rearCurtain, .off]) { mode in
                    let isSelected = camera.torchSyncMode == mode
                    Button {
                        camera.torchSyncMode = mode
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: mode.iconName)
                                .font(.caption2)
                            Text(mode == .frontCurtain ? "Front (Freeze→Trail)" : (mode == .rearCurtain ? "Rear (Trail→Freeze)" : "Off (Pure)"))
                                .font(.system(size: 10, weight: .bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(isSelected ? Color.yellow : Color.white.opacity(0.12))
                        .foregroundColor(isSelected ? .black : .white)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            }

            // Live Trail Duration (0.25s - 4.0s)
            HStack(spacing: 5) {
                Text("Durasi")
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(.white.opacity(0.75))
                ForEach(LiveTrailDurationOption.allCases) { opt in
                    let sel = camera.liveTrailDuration == opt
                    Button {
                        camera.liveTrailDuration = opt
                    } label: {
                        Text(opt.label)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .background(sel ? Color.mint : Color.white.opacity(0.12))
                            .foregroundColor(sel ? .black : .white)
                            .clipShape(Capsule())
                    }
                }
            }

            if camera.torchSyncMode != .off {
                HStack(spacing: 5) {
                    Text("Freeze")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(.white.opacity(0.75))
                    ForEach(FreezeShutterOption.allCases) { opt in
                        let sel = camera.freezeShutter == opt
                        Button {
                            camera.freezeShutter = opt
                        } label: {
                            Text(opt.rawValue)
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                                .background(sel ? Color.mint : Color.white.opacity(0.12))
                                .foregroundColor(sel ? .black : .white)
                                .clipShape(Capsule())
                        }
                    }
                    ForEach([FreezeISOOption.iso800, .iso1200, .iso1600]) { opt in
                        let sel = camera.freezeISO == opt
                        Button {
                            camera.freezeISO = opt
                        } label: {
                            Text(opt.label)
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 4)
                                .background(sel ? Color.yellow : Color.white.opacity(0.12))
                                .foregroundColor(sel ? .black : .white)
                                .clipShape(Capsule())
                        }
                    }
                }
            }

            HStack(spacing: 6) {
                Text("Blend")
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(.white.opacity(0.75))
                ForEach(StrobeBlendMode.allCases) { blend in
                    let sel = camera.strobeBlendMode == blend
                    Button {
                        camera.strobeBlendMode = blend
                    } label: {
                        Text(blend.rawValue)
                            .font(.system(size: 10, weight: .bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(sel ? Color.mint : Color.white.opacity(0.12))
                            .foregroundColor(sel ? .black : .white)
                            .clipShape(Capsule())
                    }
                }
            }

            VStack(spacing: 2) {
                HStack {
                    Text("Trail Intensity")
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.75))
                    Spacer()
                    Text("\(Int((camera.strobeTrailIntensity * 100).rounded()))%")
                        .font(.caption2.monospacedDigit().weight(.bold))
                        .foregroundColor(.mint)
                }
                Slider(value: $camera.strobeTrailIntensity, in: 0.25...1.0, step: 0.05)
                    .tint(.mint)
            }

            Text("0ms lag & 0ms celah! Efek putaran/jejak cahaya langsung tampil LIVE di layar selama \(camera.liveTrailDuration.label).")
                .font(.system(size: 10))
                .foregroundColor(.white.opacity(0.6))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func hybridControls(isInstantFreeze: Bool) -> some View {
        let accent: Color = isInstantFreeze ? .green : .cyan
        return VStack(spacing: 8) {
            // Sync Order: Front, Rear, Off
            HStack(spacing: 6) {
                ForEach([TorchSyncMode.frontCurtain, .rearCurtain, .off]) { mode in
                    let isSelected = camera.torchSyncMode == mode
                    Button {
                        camera.torchSyncMode = mode
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: mode.iconName)
                                .font(.caption2)
                            Text(mode == .frontCurtain
                                 ? (isInstantFreeze ? "Front (Freeze→Trail)" : "Front (Flash→Trail)")
                                 : (mode == .rearCurtain
                                    ? (isInstantFreeze ? "Rear (Trail→Freeze)" : "Rear (Trail→Flash)")
                                    : "Off"))
                                .font(.system(size: 10, weight: .bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(isSelected ? Color.yellow : Color.white.opacity(0.12))
                        .foregroundColor(isSelected ? .black : .white)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            }

            if camera.torchSyncMode != .off {
                if isInstantFreeze {
                    // Fast Freeze Shutter (1/125s - 1/250s) + Freeze ISO (400 - 1600)
                    HStack(spacing: 5) {
                        Text("Freeze")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(.white.opacity(0.75))
                        ForEach(FreezeShutterOption.allCases) { opt in
                            let sel = camera.freezeShutter == opt
                            Button {
                                camera.freezeShutter = opt
                            } label: {
                                Text(opt.rawValue)
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 4)
                                    .background(sel ? Color.green : Color.white.opacity(0.12))
                                    .foregroundColor(sel ? .black : .white)
                                    .clipShape(Capsule())
                            }
                        }
                    }

                    HStack(spacing: 5) {
                        Text("F-ISO")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(.white.opacity(0.75))
                        ForEach(FreezeISOOption.allCases) { opt in
                            let sel = camera.freezeISO == opt
                            Button {
                                camera.freezeISO = opt
                            } label: {
                                Text(opt.label)
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 4)
                                    .background(sel ? Color.green : Color.white.opacity(0.12))
                                    .foregroundColor(sel ? .black : .white)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                }

                // Blend Style Picker
                HStack(spacing: 6) {
                    Text("Blend")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(.white.opacity(0.75))

                    ForEach(StrobeBlendMode.allCases) { blend in
                        let isSelected = camera.strobeBlendMode == blend
                        Button {
                            camera.strobeBlendMode = blend
                        } label: {
                            Text(blend.rawValue)
                                .font(.system(size: 10, weight: .bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5)
                                .background(isSelected ? accent : Color.white.opacity(0.12))
                                .foregroundColor(isSelected ? .black : .white)
                                .clipShape(Capsule())
                        }
                    }
                }

                VStack(spacing: 2) {
                    HStack {
                        Text("Trail Intensity")
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.75))
                        Spacer()
                        Text("\(Int((camera.strobeTrailIntensity * 100).rounded()))%")
                            .font(.caption2.monospacedDigit().weight(.bold))
                            .foregroundColor(accent)
                    }
                    Slider(value: $camera.strobeTrailIntensity, in: 0.25...1.0, step: 0.05)
                        .tint(accent)
                }

                Text(isInstantFreeze
                     ? "0ms pre-flash! Jepret instan pakai Torch 100% di \(camera.freezeShutter.rawValue) (ISO \(camera.freezeISO.label)) lalu overlap Slow Trail."
                     : "Flash Strobe ASLI iPhone (terang & bersih maksimal) + Slow Trail. Pakai MF/AE Lock untuk jeda minimal.")
                    .font(.system(size: 10))
                    .foregroundColor(.white.opacity(0.6))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var torchPulseControls: some View {
        VStack(spacing: 9) {
            HStack(spacing: 6) {
                ForEach(TorchSyncMode.allCases) { mode in
                    let isSelected = camera.torchSyncMode == mode
                    Button {
                        camera.torchSyncMode = mode
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: mode.iconName)
                                .font(.caption2)
                            Text(mode.rawValue)
                                .font(.caption2.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(isSelected ? Color.yellow : Color.white.opacity(0.12))
                        .foregroundColor(isSelected ? .black : .white)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            }

            Text(camera.torchSyncMode.subtitle)
                .font(.caption2)
                .foregroundColor(.white.opacity(0.7))
                .frame(maxWidth: .infinity, alignment: .leading)

            if camera.torchSyncMode != .off {
                if camera.torchSyncMode == .frontCurtain || camera.torchSyncMode == .rearCurtain {
                    VStack(spacing: 2) {
                        HStack {
                            Text("Pulse Duration")
                                .font(.caption2)
                                .foregroundColor(.white.opacity(0.75))
                            Spacer()
                            Text("\(Int(camera.torchPulseMs)) ms")
                                .font(.caption2.monospacedDigit().weight(.bold))
                                .foregroundColor(.yellow)
                        }
                        Slider(value: $camera.torchPulseMs, in: 20...300, step: 5)
                            .tint(.yellow)
                    }

                    VStack(spacing: 2) {
                        HStack {
                            Text("Sync Fine-Tune (base 185ms)")
                                .font(.caption2)
                                .foregroundColor(.white.opacity(0.75))
                            Spacer()
                            Button {
                                camera.syncOffsetMs = 0
                            } label: {
                                Text("\(camera.syncOffsetMs >= 0 ? "+" : "")\(Int(camera.syncOffsetMs)) ms")
                                    .font(.caption2.monospacedDigit().weight(.bold))
                                    .foregroundColor(camera.syncOffsetMs == 0 ? .white.opacity(0.85) : .orange)
                            }
                        }
                        Slider(value: $camera.syncOffsetMs, in: -200...300, step: 5)
                            .tint(.orange)
                    }
                }

                VStack(spacing: 2) {
                    HStack {
                        Text("LED Power")
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.75))
                        Spacer()
                        Text("\(Int((camera.torchLevel * 100).rounded()))%")
                            .font(.caption2.monospacedDigit().weight(.bold))
                            .foregroundColor(.white)
                    }
                    Slider(value: $camera.torchLevel, in: 0.1...1.0, step: 0.05)
                        .tint(.yellow)
                }

                HStack(spacing: 8) {
                    Button {
                        camera.testTorchPulse()
                    } label: {
                        Label("Test Kedip", systemImage: "bolt.circle.fill")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.15))
                            .foregroundColor(.white)
                            .clipShape(Capsule())
                    }

                    Button {
                        camera.modelingLightOn.toggle()
                    } label: {
                        Label(camera.modelingLightOn ? "Senter Preview: ON" : "Senter Preview", systemImage: "flashlight.on.fill")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(camera.modelingLightOn ? Color.yellow : Color.white.opacity(0.15))
                            .foregroundColor(camera.modelingLightOn ? .black : .white)
                            .clipShape(Capsule())
                    }

                    Spacer()
                }
            }
        }
    }

    // MARK: - Focus Controls
    private var focusControls: some View {
        VStack(spacing: 10) {
            if camera.supportsManualFocus {
                HStack(spacing: 8) {
                    modeTogglePill(title: "AUTO AF", isActive: !camera.isManualFocus) {
                        camera.isManualFocus = false
                    }
                    modeTogglePill(title: "MANUAL MF", isActive: camera.isManualFocus) {
                        camera.isManualFocus = true
                    }
                    Spacer()
                    Text(camera.isManualFocus ? String(format: "%.2f", camera.focusLensPosition) : "Tap layar")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundColor(.white.opacity(0.8))
                }

                if camera.isManualFocus {
                    HStack(spacing: 8) {
                        Image(systemName: "camera.macro")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.7))
                        Slider(value: $camera.focusLensPosition, in: 0.0...1.0)
                            .tint(.yellow)
                        Image(systemName: "mountain.2.fill")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.7))
                    }
                }
            } else {
                Text("Lensa \(camera.activeLens.rawValue) (\(camera.activeLens.focalLabel)) menggunakan Fixed Focus hardware sehingga fokus manual tidak tersedia.")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.7))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - White Balance Controls
    private var whiteBalanceControls: some View {
        VStack(spacing: 9) {
            HStack(spacing: 8) {
                modeTogglePill(title: "AWB", isActive: !camera.isManualWB) {
                    camera.isManualWB = false
                }
                modeTogglePill(title: "MANUAL", isActive: camera.isManualWB) {
                    camera.isManualWB = true
                }
                Spacer()
                if camera.isManualWB {
                    Text("\(Int(camera.wbTemperature))K · Tint \(Int(camera.wbTint))")
                        .font(.caption2.monospacedDigit().weight(.bold))
                        .foregroundColor(.white)
                }
            }

            if camera.isManualWB {
                VStack(spacing: 2) {
                    HStack {
                        Text("Temp (Kelvin)")
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.7))
                        Spacer()
                        Text("\(Int(camera.wbTemperature))K")
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.yellow)
                    }
                    Slider(value: $camera.wbTemperature, in: 2500...8000, step: 100)
                        .tint(.yellow)
                }

                VStack(spacing: 2) {
                    HStack {
                        Text("Tint (Green ↔ Magenta)")
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.7))
                        Spacer()
                        Text("\(Int(camera.wbTint))")
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.white)
                    }
                    Slider(value: $camera.wbTint, in: -50...50, step: 2)
                        .tint(.pink)
                }

                HStack(spacing: 6) {
                    wbQuickButton("3200K", temp: 3200)
                    wbQuickButton("4500K", temp: 4500)
                    wbQuickButton("5500K", temp: 5500)
                    wbQuickButton("6800K", temp: 6800)
                }
            }
        }
    }

    private func wbQuickButton(_ label: String, temp: Float) -> some View {
        Button {
            camera.wbTemperature = temp
            camera.wbTint = 0
        } label: {
            Text(label)
                .font(.caption2.monospacedDigit().weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(abs(camera.wbTemperature - temp) < 150 ? Color.yellow : Color.white.opacity(0.12))
                .foregroundColor(abs(camera.wbTemperature - temp) < 150 ? .black : .white)
                .clipShape(Capsule())
        }
    }

    private func modeTogglePill(title: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: .bold))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(isActive ? Color.yellow : Color.white.opacity(0.12))
                .foregroundColor(isActive ? .black : .white)
                .clipShape(Capsule())
        }
    }
}
