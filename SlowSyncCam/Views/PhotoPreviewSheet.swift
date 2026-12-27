import SwiftUI

struct PhotoPreviewSheet: View {
    let shot: CapturedShotInfo
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                VStack(spacing: 12) {
                    Spacer()
                    Image(uiImage: shot.image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .padding(.horizontal, 8)
                    Spacer()

                    VStack(spacing: 8) {
                        HStack(spacing: 8) {
                            metaBadge(shot.lensText, icon: "camera.aperture")
                            metaBadge(shot.shutterText, icon: "timer")
                            metaBadge(shot.isoText, icon: "dial.medium")
                        }
                        HStack(spacing: 8) {
                            metaBadge(shot.syncText, icon: "bolt.fill")
                            metaBadge(shot.formatText, icon: "doc.richtext")
                            metaBadge(shot.timingText, icon: "stopwatch")
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 16)
                }
            }
            .navigationTitle("Foto Terakhir")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ShareLink(item: Image(uiImage: shot.image), preview: SharePreview("SlowSync Photo", image: Image(uiImage: shot.image))) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Selesai") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func metaBadge(_ text: String, icon: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption2)
                .foregroundColor(.yellow)
            Text(text)
                .font(.caption2.monospacedDigit().weight(.semibold))
                .foregroundColor(.white)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.12))
        .clipShape(Capsule())
    }
}
