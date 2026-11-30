import AVFoundation
import SwiftUI
import UIKit

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    let forcedOrientation: AVCaptureVideoOrientation?
    let onFocus: (CGPoint) -> Void
    let onOrientationChanged: (AVCaptureVideoOrientation) -> Void

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.videoPreviewLayer.session = session
        view.videoPreviewLayer.videoGravity = .resizeAspectFill
        view.forcedOrientation = forcedOrientation
        view.onFocus = onFocus
        view.onOrientationChanged = onOrientationChanged
        view.updateOrientation()
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.videoPreviewLayer.session = session
        uiView.forcedOrientation = forcedOrientation
        uiView.onFocus = onFocus
        uiView.onOrientationChanged = onOrientationChanged
        uiView.updateOrientation()
    }
}

final class PreviewView: UIView {
    var forcedOrientation: AVCaptureVideoOrientation?
    var onFocus: ((CGPoint) -> Void)?
    var onOrientationChanged: ((AVCaptureVideoOrientation) -> Void)?

    private let focusIndicator: UIView = {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 76, height: 76))
        view.layer.borderWidth = 1.5
        view.layer.borderColor = UIColor.systemYellow.cgColor
        view.layer.cornerRadius = 5
        view.alpha = 0
        view.isUserInteractionEnabled = false
        return view
    }()

    override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }

    var videoPreviewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateOrientation()
    }

    private func commonInit() {
        addSubview(focusIndicator)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        addGestureRecognizer(tap)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(orientationDidChange),
            name: UIDevice.orientationDidChangeNotification,
            object: nil
        )
    }

    @objc
    private func handleTap(_ recognizer: UITapGestureRecognizer) {
        let layerPoint = recognizer.location(in: self)
        let devicePoint = videoPreviewLayer.captureDevicePointConverted(fromLayerPoint: layerPoint)

        onFocus?(devicePoint)
        showFocusIndicator(at: layerPoint)
    }

    private func showFocusIndicator(at point: CGPoint) {
        focusIndicator.center = point
        focusIndicator.transform = CGAffineTransform(scaleX: 1.25, y: 1.25)
        focusIndicator.alpha = 1

        UIView.animate(
            withDuration: 0.18,
            animations: {
                self.focusIndicator.transform = .identity
            },
            completion: { _ in
                UIView.animate(
                    withDuration: 0.25,
                    delay: 0.65,
                    options: [.curveEaseOut],
                    animations: {
                        self.focusIndicator.alpha = 0
                    }
                )
            }
        )
    }

    @objc
    private func orientationDidChange() {
        updateOrientation()
    }

    func updateOrientation() {
        guard let connection = videoPreviewLayer.connection,
              connection.isVideoOrientationSupported else {
            return
        }

        let orientation = forcedOrientation ?? resolvedVideoOrientation()
        connection.videoOrientation = orientation
        onOrientationChanged?(orientation)
    }

    private func resolvedVideoOrientation() -> AVCaptureVideoOrientation {
        if let interfaceOrientation = window?.windowScene?.interfaceOrientation {
            switch interfaceOrientation {
            case .portrait:
                return .portrait
            case .portraitUpsideDown:
                return .portraitUpsideDown
            case .landscapeLeft:
                return .landscapeLeft
            case .landscapeRight:
                return .landscapeRight
            default:
                break
            }
        }

        switch UIDevice.current.orientation {
        case .portrait:
            return .portrait
        case .portraitUpsideDown:
            return .portraitUpsideDown
        case .landscapeLeft:
            return .landscapeRight
        case .landscapeRight:
            return .landscapeLeft
        default:
            return .portrait
        }
    }
}
