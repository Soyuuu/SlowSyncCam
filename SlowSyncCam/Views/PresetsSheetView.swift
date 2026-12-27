import SwiftUI

struct PresetsSheetView: View {
    @ObservedObject var camera: CameraManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Preset Siap Pakai") {
                    ForEach(ShootingPreset.builtIn) { preset in
                        Button {
                            camera.applyPreset(preset)
                            dismiss()
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: preset.icon)
                                    .font(.title3)
                                    .foregroundColor(.yellow)
                                    .frame(width: 30)

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(preset.name)
                                        .font(.headline)
                                        .foregroundColor(.primary)
                                    Text(preset.subtitle)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }

                Section("Tips Slow-Sync Flash iPhone 11 Pro") {
                    tipRow(
                        icon: "bolt.badge.clock.fill",
                        title: "Rear vs Front Curtain",
                        detail: "Rear Sync membuat jejak cahaya di belakang arah gerak subjek (natural untuk panning/lampu jalan). Front Sync membekukan subjek di awal."
                    )
                    tipRow(
                        icon: "dial.low.fill",
                        title: "Kunci ISO Rendah (32–100)",
                        detail: "Di ruangan gelap/malam, pakai ISO 32–64 supaya lampu sekitar cuma jadi streak tipis dan subjek utama bersih kena kedipan LED."
                    )
                    tipRow(
                        icon: "eye.fill",
                        title: "Bright Viewfinder (VF)",
                        detail: "Aktifkan Bright VF di tab S agar layar tetap terang saat membidik di tempat gelap; kamera otomatis pindah ke setting manual tepat saat memotret."
                    )
                    tipRow(
                        icon: "slider.horizontal.3",
                        title: "Pulse Duration & Fine-Tune",
                        detail: "40–60ms = freeze lebih tajam tapi lebih redup. 80–120ms = lebih terang. Geser Sync Fine-Tune bila kedipan terasa terlalu cepat/telat."
                    )
                }
            }
            .navigationTitle("Preset & Panduan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Tutup") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func tipRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .foregroundColor(.yellow)
                .frame(width: 22)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
