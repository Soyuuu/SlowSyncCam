# SlowSync Cam (iOS)

Aplikasi kamera manual iOS berbasis SwiftUI & `AVFoundation` untuk memotret **Slow Shutter + Torch Pulse Flash** (Front-Curtain & Rear-Curtain Sync), dioptimalkan untuk **iPhone 11 Pro** (0.5× Ultra-Wide, 1× Wide, 2× Telephoto) dan iOS 17 – iOS 27+.

## Fitur Utama
- **Multi-Lensa**: Pindah cepat antara `0.5×` (13mm), `1×` (26mm), dan `2×` (52mm) + pinch-to-zoom.
- **Manual Shutter & ISO**: Shutter hingga batas hardware lensa (1s di iPhone 11 Pro Wide), ISO manual hingga minISO (32), lengkap dengan mode **Bright Viewfinder** (layar tetap terang saat membidik di ruangan gelap, otomatis kunci manual tepat saat jepret).
- **Torch Pulse Sync**:
  - **Front-Curtain**: LED berkedip di awal shutter (subjek freeze dulu, trail cahaya mengikuti).
  - **Rear-Curtain**: LED berkedip di akhir shutter (jejak cahaya dulu, subjek freeze di akhir).
  - **Hold (Continuous)**: LED menyala selama shutter terbuka.
  - **Off**: Pure manual long exposure.
  - Atur **Pulse Duration** (`20ms – 300ms`), **LED Power** (`10% – 100%`), **Sync Fine-Tune** (`-80ms` s/d `+150ms`), tombol **Test Kedip**, dan **Senter Preview**.
- **Manual Focus & Tap-to-Focus**: Fokus manual slider (Macro ↔ Infinity) untuk lensa yang mendukung + tap layar untuk AF.
- **Manual White Balance**: Kontrol Kelvin (`2500K – 8000K`) & Tint.
- **Preset Siap Pakai**: *Street Rear-Sync*, *Party Freeze*, *Light Trail Drama*, *Fast Snap Flash*, *Pure Long Exposure*.
- **Utilitas**: Self-Timer (`3s / 10s`), Grid Rule-of-Thirds, pilihan format `HEIF / JPEG`, dan preview foto terakhir + EXIF.

## Cara Build `.ipa` Tanpa Mac (GitHub Actions)
1. Buat repository baru di GitHub (Public atau Private).
2. Push isi folder `G:\Camera` ke repo tersebut:
   ```powershell
   cd G:\Camera
   git branch -M main
   git remote add origin https://github.com/<USERNAME>/<NAMA-REPO>.git
   git push -u origin main
   ```
3. Buka tab **Actions** di GitHub → klik workflow **Build iOS IPA** → tunggu ~2 menit sampai selesai.
4. Download file **SlowSyncCam-iOS-IPA** di bagian **Artifacts**, ekstrak `.zip`-nya untuk mendapatkan `SlowSyncCam.ipa`.
5. Install `SlowSyncCam.ipa` ke iPhone menggunakan **Sideloadly**, **AltStore**, atau **SideStore**.
