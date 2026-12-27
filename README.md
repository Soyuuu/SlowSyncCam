# SlowSync Cam (iOS) — v1.8.0

A lightweight SwiftUI & `AVFoundation` manual camera app for **slow shutter + torch pulse flash** (*front- & rear-curtain sync*), optimized for iPhone 11 Pro (iOS 17+).

## Key Features
- **Torch Pulse Sync:** `Front`, `Rear`, `Hold` (continuous), and `Off` modes with calibrated pre-shutter timing, `Pulse Duration` (20–300 ms), `LED Power` (10–100%), `Sync Fine-Tune` (-200 to +300 ms), test pulse, and modeling light.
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
