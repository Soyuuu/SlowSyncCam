import AVFoundation
import AVKit
import SwiftUI
import UIKit

struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession
    let isVolumeShutterEnabled: Bool
    let onTapToFocus: (CGPoint, CGPoint) -> Void
    let onPinchZoom: (CGFloat) -> Void
    let onPinchEnded: () -> Void
    let onVolumeDownShutter: () -> Void

    func makeUIView(context: Context) -> PreviewContainerView {
        let view = PreviewContainerView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.backgroundColor = .black

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        view.addGestureRecognizer(tap)

        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePinch(_:)))
        view.addGestureRecognizer(pinch)

        if #available(iOS 17.2, *) {
            let coordinator = context.coordinator
            let interaction = AVCaptureEventInteraction(
                primary: { event in
                    if event.phase == .began {
                        coordinator.parent.onVolumeDownShutter()
                    }
                },
                secondary: { _ in }
            )
            interaction.isEnabled = isVolumeShutterEnabled
            view.addInteraction(interaction)
            coordinator.captureInteractionStorage = interaction
        }

        return view
    }

    func updateUIView(_ uiView: PreviewContainerView, context: Context) {
        context.coordinator.parent = self
        if uiView.previewLayer.session !== session {
            uiView.previewLayer.session = session
        }
        if #available(iOS 17.2, *),
           let interaction = context.coordinator.captureInteractionStorage as? AVCaptureEventInteraction {
            interaction.isEnabled = isVolumeShutterEnabled
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class PreviewContainerView: UIView {
        override class var layerClass: AnyClass {
            AVCaptureVideoPreviewLayer.self
        }

        var previewLayer: AVCaptureVideoPreviewLayer {
            return layer as! AVCaptureVideoPreviewLayer
        }
    }

    final class Coordinator: NSObject {
        var parent: CameraPreviewView
        var captureInteractionStorage: Any?

        init(_ parent: CameraPreviewView) {
            self.parent = parent
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view as? PreviewContainerView else { return }
            let location = gesture.location(in: view)
            let devicePoint = view.previewLayer.captureDevicePointConverted(fromLayerPoint: location)
            parent.onTapToFocus(devicePoint, location)
        }

        @objc func handlePinch(_ gesture: UIPinchGestureRecognizer) {
            switch gesture.state {
            case .changed:
                parent.onPinchZoom(gesture.scale)
            case .ended, .cancelled, .failed:
                parent.onPinchEnded()
            default:
                break
            }
        }
    }
}

struct RuleOfThirdsGrid: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            Path { path in
                path.move(to: CGPoint(x: w / 3, y: 0))
                path.addLine(to: CGPoint(x: w / 3, y: h))
                path.move(to: CGPoint(x: 2 * w / 3, y: 0))
                path.addLine(to: CGPoint(x: 2 * w / 3, y: h))

                path.move(to: CGPoint(x: 0, y: h / 3))
                path.addLine(to: CGPoint(x: w, y: h / 3))
                path.move(to: CGPoint(x: 0, y: 2 * h / 3))
                path.addLine(to: CGPoint(x: w, y: 2 * h / 3))
            }
            .stroke(Color.white.opacity(0.28), lineWidth: 0.7)
        }
        .allowsHitTesting(false)
    }
}

struct FocusReticleView: View {
    let point: CGPoint

    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .stroke(Color.yellow, lineWidth: 1.6)
            .frame(width: 68, height: 68)
            .position(point)
            .shadow(color: .black.opacity(0.5), radius: 2)
            .allowsHitTesting(false)
    }
}
