# SlowSync Cam (iOS) — v2.3.0

A lightweight SwiftUI & `AVFoundation` manual camera app for **slow shutter + flash sync** (*Live Trail*, *Instant Freeze*, *True Hardware Strobe Hybrid*, & *Torch Pulse*), optimized for iPhone 11 Pro (iOS 17+).

## Key Features
- **4 Flash Sync Engines (v2.3):**
  - **Live Trail (0 ms Lag · Live Preview):** Uses `AVCaptureVideoDataOutput` + real-time Metal/CoreImage GPU accumulation (`0.25s – 4.0s`) with 0 ms freeze-to-trail gap, ideal for spinning/swirl portraits (`Front`, `Rear`, or `Off` pure long exposure) while watching trails build live on screen.
  - **Instant Freeze (0 ms Pre-Flash · 12 MP):** Uses LED Torch 100% with an ultra-fast manual freeze shot (`1/125s` · `1/160s` · `1/250s`, ISO `400–1600`) followed by a manual **slow shutter trail** (`Front` or `Rear`).
  - **True Strobe Hybrid:** Uses the iPhone's **real full-power hardware flash strobe** (`flashMode = .on`, <10 ms burst) with iOS 17 `isResponsiveCaptureEnabled` + `isFastCapturePrioritizationEnabled` + pre-warmed flash pipeline, overlapped with a manual slow shutter trail (`Lighten`, `Screen`, `Balanced` + `Trail Intensity`).
  - **Torch Pulse (1-Frame):** Single-frame `Front`, `Rear`, `Hold`, and `Off` LED pulse modes (supports 12-bit RAW) with calibrated pre-shutter timing, `Pulse Duration` (20–300 ms), `LED Power` (10–100%), `Sync Fine-Tune` (-200 to +300 ms), test pulse, and modeling light.
- **Toggleable AutoLock + Manual AE/AF Lock:** 1-tap `AutoLock` toggle to immediately freeze AF/AE/WB upon pressing shutter, plus a dedicated manual `AE/AF` lock button.
- **Multi-Lens:** Switch between `0.5×` (13mm), `1×` (26mm), and `2×` (52mm) with pinch-to-zoom.
- **A / S / M Exposure Modes:** Full `Auto`, `Shutter Priority (Auto ISO)` with **EV Bias** (-2.0 to +2.0) and **Max Auto ISO Cap** (`100–800 / Max`) to prevent blown-out flash shots in dark rooms, and full `Manual`.
- **Fast Manual Shutter:** Instant 1-shot bracketed capture (`AVCapturePhotoBracketSettings`) with quick presets including `1/10s`, `1/8s`, `1/4s`, `1/2s`, and `1s`.
- **Bright Viewfinder:** Keeps preview bright in low light, drops into `.custom` exposure on shutter press for natural tones, then auto-restores.
- **RAW & Flash HDR:** `HEIF`, `JPEG`, `RAW` (12-bit Bayer `.dng`), and `RAW+` (`RAW + JPEG`), plus a toggleable soft **Flash HDR** highlight roll-off (EXIF preserved). *(Ultra-Wide `0.5×` automatically falls back to JPEG when RAW is selected.)*
- **Manual Focus & WB:** AF tap-to-focus, manual focus slider, and Kelvin/Tint white balance.
- **Auto-Save & Extras:** Persists all settings across restarts (`UserDefaults`), **Volume Down** hardware shutter shortcut (`AVCaptureEventInteraction`), built-in **Photos Gallery Browser** (swipe + 3-column grid, share, delete, RAW badge), 6 presets, self-timer (`3s/10s`), rule-of-thirds grid, and exposure progress ring.
- **No-Mac CI Build:** Automated unsigned `.ipa` builds via GitHub Actions + XcodeGen, ready to sideload with Sideloadly / AltStore / SideStore.

## Build `.ipa` Without a Mac (GitHub Actions)
1. Open the **Actions** tab on GitHub and select the latest **Build iOS IPA** workflow run.
2. Under **Artifacts**, download **SlowSyncCam-iOS-IPA** and extract `SlowSyncCam.ipa`.
3. Sideload `SlowSyncCam.ipa` onto your iPhone using **Sideloadly**, **AltStore**, or **SideStore**.
4. Trust the developer profile in **Settings → General → VPN & Device Management**, then launch **SlowSync**.
