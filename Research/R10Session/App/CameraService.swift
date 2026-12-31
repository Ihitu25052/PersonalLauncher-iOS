import AVFoundation
import Foundation
import Combine
import UIKit

enum CaptureFraming: String, CaseIterable, Identifiable {
    case portrait
    case virtualLandscapeRight

    var id: String { rawValue }

    var accessibilityTitle: String {
        switch self {
        case .portrait:
            return "Portrait capture"
        case .virtualLandscapeRight:
            return "Virtual landscape capture"
        }
    }
}

enum LensPreset: String, CaseIterable, Identifiable {
    case ultraWide
    case wide
    case telephoto

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ultraWide: return "0.5×"
        case .wide: return "1×"
        case .telephoto: return "3×"
        }
    }
}

final class CameraService: NSObject, ObservableObject {
    static let isSimulator: Bool = {
        #if targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }()

    let session = AVCaptureSession()

    @Published private(set) var isReady = false
    @Published private(set) var permissionDenied = false
    @Published private(set) var selectedLens: LensPreset = .wide
    @Published private(set) var availableLensPresets: Set<LensPreset> = [.wide]
    @Published private(set) var displayZoom: CGFloat = 1.0
    @Published private(set) var flashMode: AVCaptureDevice.FlashMode = .off
    @Published private(set) var usingFrontCamera = false
    @Published private(set) var maxPhotoDescription = "Auto"
    @Published private(set) var captureFraming: CaptureFraming = .portrait

    var isPhysicalTelephotoAvailable: Bool {
        #if targetEnvironment(simulator)
        false
        #else
        AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back) != nil
        #endif
    }

    var onPhotoCaptured: ((Data) -> Void)?

    private let sessionQueue = DispatchQueue(label: "tethercam.camera.session")
    private let photoOutput = AVCapturePhotoOutput()
    private var videoInput: AVCaptureDeviceInput?
    private var configuredPhotoDimensions: CMVideoDimensions?
    private var currentVideoOrientation: AVCaptureVideoOrientation = .portrait
    private var continuousAutoFocusEnabled = true
    private var telephotoLockEnabled = false
    private var activeDisplayZoom: CGFloat = 1.0
    private var mockFrameIndex = 0

    private let plCameraLock = NSLock()
    private var plWantsCamera = false
    private func plSetCameraWanted(_ value: Bool) {
        plCameraLock.lock(); defer { plCameraLock.unlock() }; plWantsCamera = value
    }
    private var plCameraWanted: Bool {
        plCameraLock.lock(); defer { plCameraLock.unlock() }; return plWantsCamera
    }

    func start() {
        plSetCameraWanted(true)
        #if targetEnvironment(simulator)
        DispatchQueue.main.async {
            self.permissionDenied = false
            self.isReady = true
            self.availableLensPresets = Set(LensPreset.allCases)
            self.selectedLens = .wide
            self.displayZoom = 1.0
            self.maxPhotoDescription = "Mock 1200 × 1600"
        }
        return
        #else
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndStart()

        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                guard let self else { return }

                if granted {
                    self.configureAndStart()
                } else {
                    DispatchQueue.main.async {
                        self.permissionDenied = true
                    }
                }
            }

        default:
            DispatchQueue.main.async {
                self.permissionDenied = true
            }
        }
        #endif
    }

    func stop() {
        plSetCameraWanted(false)
        #if targetEnvironment(simulator)
        return
        #else
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
        #endif
    }

    func setVideoOrientation(_ orientation: AVCaptureVideoOrientation) {
        currentVideoOrientation = orientation
    }

    func setCaptureFraming(_ framing: CaptureFraming) {
        if Thread.isMainThread {
            captureFraming = framing
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.captureFraming = framing
            }
        }
    }

    private var effectiveVideoOrientation: AVCaptureVideoOrientation {
        switch captureFraming {
        case .portrait:
            return currentVideoOrientation
        case .virtualLandscapeRight:
            return .landscapeRight
        }
    }

    func capturePhoto() {
        #if targetEnvironment(simulator)
        mockFrameIndex += 1
        if let data = makeMockJPEG(index: mockFrameIndex, lens: selectedLens) {
            let orientedData = applyVirtualLandscapeRotationIfNeeded(data)

            DispatchQueue.main.async { [weak self] in
                self?.onPhotoCaptured?(orientedData)
            }
        }
        return
        #else
        sessionQueue.async { [weak self] in
            guard let self, self.isReady else { return }

            if let connection = self.photoOutput.connection(with: .video),
               connection.isVideoOrientationSupported {
                connection.videoOrientation = self.effectiveVideoOrientation
            }

            let settings = AVCapturePhotoSettings(
                format: [AVVideoCodecKey: AVVideoCodecType.jpeg]
            )

            settings.photoQualityPrioritization = .quality

            if let dimensions = self.configuredPhotoDimensions {
                settings.maxPhotoDimensions = dimensions
            }

            if let device = self.videoInput?.device,
               device.hasFlash,
               !self.usingFrontCamera {
                settings.flashMode = self.flashMode
            }

            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
        #endif
    }

    func setContinuousAutoFocus(_ enabled: Bool) {
        continuousAutoFocusEnabled = enabled

        #if targetEnvironment(simulator)
        return
        #else
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoInput?.device else { return }

            do {
                try device.lockForConfiguration()

                if enabled, device.isFocusModeSupported(.continuousAutoFocus) {
                    device.focusMode = .continuousAutoFocus
                } else if !enabled, device.isFocusModeSupported(.locked) {
                    device.focusMode = .locked
                }

                device.unlockForConfiguration()
            } catch {
                print("Auto focus setting failed:", error)
            }
        }
        #endif
    }

    func focus(at devicePoint: CGPoint) {
        #if targetEnvironment(simulator)
        return
        #else
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoInput?.device else { return }

            do {
                try device.lockForConfiguration()

                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = devicePoint

                    if device.isFocusModeSupported(.autoFocus) {
                        device.focusMode = .autoFocus
                    } else if device.isFocusModeSupported(.continuousAutoFocus) {
                        device.focusMode = .continuousAutoFocus
                    }
                }

                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = devicePoint

                    if device.isExposureModeSupported(.continuousAutoExposure) {
                        device.exposureMode = .continuousAutoExposure
                    } else if device.isExposureModeSupported(.autoExpose) {
                        device.exposureMode = .autoExpose
                    }
                }

                device.unlockForConfiguration()
            } catch {
                print("Tap focus failed:", error)
            }
        }
        #endif
    }

    func selectLens(_ preset: LensPreset) {
        #if targetEnvironment(simulator)
        selectedLens = preset

        switch preset {
        case .ultraWide:
            displayZoom = 0.5
        case .wide:
            displayZoom = 1.0
        case .telephoto:
            displayZoom = 3.0
        }
        return
        #else
        sessionQueue.async { [weak self] in
            guard
                let self,
                let device = self.videoInput?.device,
                device.position == .back
            else { return }

            if self.telephotoLockEnabled, preset == .telephoto {
                print("ZOOM_REQUEST 3.0x")
                self.switchToPhysicalTelephoto(at: 3.0)
                return
            }

            let zoomDevice: AVCaptureDevice
            if device.deviceType == .builtInTelephotoCamera {
                guard let virtualRear = self.makeCaptureDevice(position: .back),
                      virtualRear.deviceType != .builtInTelephotoCamera,
                      self.replaceVideoInput(with: virtualRear) else { return }
                zoomDevice = virtualRear
                self.configureAutomaticVirtualCameraSwitching(for: virtualRear)
                print("RETURN_TO_VIRTUAL_CAMERA")
            } else {
                zoomDevice = device
            }

            guard self.lensPresets(for: zoomDevice).contains(preset) else { return }
            self.applyVirtualZoom(for: preset, on: zoomDevice)
        }
        #endif
    }

    /// Continuous user-facing zoom where 1.0 means the normal wide camera.
    /// On Apple's virtual dual/triple cameras, changing videoZoomFactor across
    /// the device switch-over factors automatically transitions between the
    /// ultra-wide, wide and telephoto physical cameras.
    func setDisplayZoom(_ requestedZoom: CGFloat) {
        #if targetEnvironment(simulator)
        let clamped = max(0.5, min(requestedZoom, 8.0))
        displayZoom = clamped

        if clamped < 0.95 {
            selectedLens = .ultraWide
        } else if clamped >= 2.95 {
            selectedLens = .telephoto
        } else {
            selectedLens = .wide
        }
        return
        #else
        sessionQueue.async { [weak self] in
            guard let self, let device = self.videoInput?.device else { return }

            if (requestedZoom >= 3.0 && device.deviceType != .builtInTelephotoCamera)
                || (requestedZoom < 3.0 && device.deviceType == .builtInTelephotoCamera) {
                print(String(format: "ZOOM_REQUEST %.1fx", Double(requestedZoom)))
            }
            if self.telephotoLockEnabled, device.position == .back {
                if requestedZoom >= 3.0 {
                    self.switchToPhysicalTelephoto(at: requestedZoom)
                    return
                }
                if device.deviceType == .builtInTelephotoCamera {
                    self.returnToVirtualCamera(at: requestedZoom)
                    return
                }
            }
            self.applyVirtualZoom(requestedZoom, on: device)
        }
        #endif
    }

    func setTelephotoLock(_ enabled: Bool) {
        #if targetEnvironment(simulator)
        telephotoLockEnabled = enabled
        print(enabled ? "TELE_LOCK_ON" : "TELE_LOCK_OFF")
        #else
        sessionQueue.async { [weak self] in
            guard let self, self.telephotoLockEnabled != enabled else { return }
            self.telephotoLockEnabled = enabled
            print(enabled ? "TELE_LOCK_ON" : "TELE_LOCK_OFF")

            guard let device = self.videoInput?.device,
                  device.position == .back else { return }
            if enabled, self.activeDisplayZoom >= 3.0 {
                self.switchToPhysicalTelephoto(at: self.activeDisplayZoom)
            } else if !enabled, device.deviceType == .builtInTelephotoCamera {
                self.returnToVirtualCamera(at: self.activeDisplayZoom)
            }
        }
        #endif
    }

    private func applyVirtualZoom(for preset: LensPreset, on device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()
            let requested = zoomFactor(for: preset, on: device)
            let applied = max(device.minAvailableVideoZoomFactor,
                              min(requested, device.maxAvailableVideoZoomFactor))
            device.videoZoomFactor = applied
            device.unlockForConfiguration()

            let display = displayZoomFactor(forDeviceZoomFactor: applied, on: device)
            activeDisplayZoom = display
            DispatchQueue.main.async {
                self.selectedLens = preset
                self.displayZoom = display
            }
        } catch {
            print("Lens selection failed:", error)
        }
    }

    private func applyVirtualZoom(_ requested: CGFloat, on device: AVCaptureDevice) {
        let minimum = displayZoomFactor(
            forDeviceZoomFactor: device.minAvailableVideoZoomFactor,
            on: device
        )
        let maximum = min(
            10.0,
            displayZoomFactor(
                forDeviceZoomFactor: device.maxAvailableVideoZoomFactor,
                on: device
            )
        )
        let clamped = max(minimum, min(requested, maximum))
        let deviceZoom = deviceZoomFactor(forDisplayZoomFactor: clamped, on: device)

        do {
            try device.lockForConfiguration()
            device.videoZoomFactor = max(
                device.minAvailableVideoZoomFactor,
                min(deviceZoom, device.maxAvailableVideoZoomFactor)
            )
            device.unlockForConfiguration()
            activeDisplayZoom = clamped

            let preset = displayPreset(for: clamped, on: device)
            DispatchQueue.main.async {
                self.displayZoom = clamped
                self.selectedLens = preset
            }
        } catch {
            print("Pinch zoom failed:", error)
        }
    }

    private func switchToPhysicalTelephoto(at requestedDisplayZoom: CGFloat) {
        guard let telephoto = AVCaptureDevice.default(
            .builtInTelephotoCamera,
            for: .video,
            position: .back
        ) else {
            print("PHYSICAL_TELE_UNAVAILABLE")
            return
        }

        let isSwitchingDevice = videoInput?.device.uniqueID != telephoto.uniqueID
        if isSwitchingDevice {
            print("PHYSICAL_TELE_SWITCH_BEGIN")
            guard replaceVideoInput(with: telephoto) else { return }
        }

        do {
            let nativeZoom = max(
                telephoto.minAvailableVideoZoomFactor,
                min(1.0, telephoto.maxAvailableVideoZoomFactor)
            )
            let maximumDisplayZoom = min(
                10.0,
                3.0 * telephoto.maxAvailableVideoZoomFactor / nativeZoom
            )
            let display = max(3.0, min(requestedDisplayZoom, maximumDisplayZoom))
            let requestedDeviceZoom = nativeZoom * (display / 3.0)
            let appliedDeviceZoom = max(
                telephoto.minAvailableVideoZoomFactor,
                min(requestedDeviceZoom, telephoto.maxAvailableVideoZoomFactor)
            )

            try telephoto.lockForConfiguration()
            telephoto.videoZoomFactor = appliedDeviceZoom
            telephoto.unlockForConfiguration()

            let actualDisplayZoom = 3.0 * appliedDeviceZoom / nativeZoom
            activeDisplayZoom = actualDisplayZoom
            DispatchQueue.main.async {
                self.usingFrontCamera = false
                self.selectedLens = .telephoto
                self.displayZoom = actualDisplayZoom
            }
            if isSwitchingDevice {
                print("PHYSICAL_TELE_SWITCH_SUCCESS display=\(actualDisplayZoom) deviceZoom=\(appliedDeviceZoom)")
            }
        } catch {
            print("Physical telephoto zoom configuration failed:", error)
        }
    }

    private func returnToVirtualCamera(at displayZoom: CGFloat) {
        guard let virtualRear = makeCaptureDevice(position: .back),
              virtualRear.deviceType != .builtInTelephotoCamera,
              replaceVideoInput(with: virtualRear) else {
            print("RETURN_TO_VIRTUAL_CAMERA_FAILED")
            return
        }
        configureAutomaticVirtualCameraSwitching(for: virtualRear)
        print("RETURN_TO_VIRTUAL_CAMERA")
        applyVirtualZoom(displayZoom, on: virtualRear)
        let presets = lensPresets(for: virtualRear)
        DispatchQueue.main.async {
            self.availableLensPresets = presets
        }
    }

    /// Replaces only the session's video input. The existing session and photo output stay attached.
    private func replaceVideoInput(with device: AVCaptureDevice) -> Bool {
        do {
            let newInput = try AVCaptureDeviceInput(device: device)
            let oldInput = videoInput
            if oldInput?.device.uniqueID == device.uniqueID { return true }

            session.beginConfiguration()
            if let oldInput { session.removeInput(oldInput) }
            guard session.canAddInput(newInput) else {
                if let oldInput, session.canAddInput(oldInput) {
                    session.addInput(oldInput)
                }
                session.commitConfiguration()
                print("Camera input replacement rejected by session")
                return false
            }

            session.addInput(newInput)
            videoInput = newInput
            configurePhotoDimensions(for: device)
            configureAutofocus(for: device)
            configureAutomaticVirtualCameraSwitching(for: device)
            session.commitConfiguration()
            return true
        } catch {
            print("Camera input replacement failed:", error)
            return false
        }
    }

    func cycleFlashMode() {
        #if targetEnvironment(simulator)
        flashMode = nextFlashMode(after: flashMode)
        return
        #else
        sessionQueue.async { [weak self] in
            guard let self else { return }
            let next = self.nextFlashMode(after: self.flashMode)

            DispatchQueue.main.async {
                self.flashMode = next
            }
        }
        #endif
    }

    func switchCamera() {
        #if targetEnvironment(simulator)
        usingFrontCamera.toggle()
        availableLensPresets = usingFrontCamera ? [.wide] : Set(LensPreset.allCases)

        if usingFrontCamera {
            selectedLens = .wide
            displayZoom = 1.0
        }
        return
        #else
        sessionQueue.async { [weak self] in
            guard let self else { return }

            let targetPosition: AVCaptureDevice.Position =
                self.videoInput?.device.position == .front ? .back : .front

            guard let newDevice = self.makeCaptureDevice(position: targetPosition) else {
                return
            }

            do {
                let newInput = try AVCaptureDeviceInput(device: newDevice)

                self.session.beginConfiguration()
                let oldInput = self.videoInput

                if let oldInput {
                    self.session.removeInput(oldInput)
                }

                guard self.session.canAddInput(newInput) else {
                    if let oldInput, self.session.canAddInput(oldInput) {
                        self.session.addInput(oldInput)
                    }
                    self.session.commitConfiguration()
                    return
                }

                self.session.addInput(newInput)
                self.videoInput = newInput

                self.configurePhotoDimensions(for: newDevice)
                self.configureAutofocus(for: newDevice)
                self.configureAutomaticVirtualCameraSwitching(for: newDevice)
                self.applyDefaultLens(on: newDevice)
                self.session.commitConfiguration()

                DispatchQueue.main.async {
                    self.usingFrontCamera = targetPosition == .front
                    self.availableLensPresets = self.lensPresets(for: newDevice)
                    self.selectedLens = .wide
                    self.displayZoom = 1.0

                    if targetPosition == .front {
                        self.flashMode = .off
                    }
                }
                self.activeDisplayZoom = 1.0
            } catch {
                print("Camera switch failed:", error)
            }
        }
        #endif
    }

    func isLensAvailable(_ preset: LensPreset) -> Bool {
        availableLensPresets.contains(preset)
    }

    var flashIconName: String {
        switch flashMode {
        case .off: return "bolt.slash.fill"
        case .on: return "bolt.fill"
        case .auto: return "bolt.badge.a.fill"
        @unknown default: return "bolt.slash.fill"
        }
    }

    private func configureAndStart() {
        sessionQueue.async { [weak self] in
            guard let self, self.plCameraWanted else { return }

            do {
                self.session.beginConfiguration()
                self.session.sessionPreset = .photo

                if self.videoInput == nil {
                    guard let device = self.makeCaptureDevice(position: .back) else {
                        self.session.commitConfiguration()
                        throw CameraError.noRearCamera
                    }

                    let input = try AVCaptureDeviceInput(device: device)

                    guard self.session.canAddInput(input) else {
                        self.session.commitConfiguration()
                        throw CameraError.cannotAddInput
                    }

                    self.session.addInput(input)
                    self.videoInput = input
                }

                if !self.session.outputs.contains(where: { $0 === self.photoOutput }) {
                    guard self.session.canAddOutput(self.photoOutput) else {
                        self.session.commitConfiguration()
                        throw CameraError.cannotAddOutput
                    }

                    self.session.addOutput(self.photoOutput)
                }

                self.photoOutput.maxPhotoQualityPrioritization = .quality

                if let device = self.videoInput?.device {
                    self.configurePhotoDimensions(for: device)
                    self.configureAutofocus(for: device)
                    self.configureAutomaticVirtualCameraSwitching(for: device)
                    self.applyDefaultLens(on: device)
                }

                if let connection = self.photoOutput.connection(with: .video),
                   connection.isVideoOrientationSupported {
                    connection.videoOrientation = self.effectiveVideoOrientation
                }

                self.session.commitConfiguration()

                if self.plCameraWanted && !self.session.isRunning {
                    self.session.startRunning()
                }

                if let device = self.videoInput?.device {
                    let presets = self.lensPresets(for: device)

                    DispatchQueue.main.async {
                        self.isReady = true
                        self.usingFrontCamera = device.position == .front
                        self.availableLensPresets = presets
                        self.selectedLens = .wide
                        self.displayZoom = 1.0
                    }
                }
            } catch {
                print("Camera configuration failed:", error)

                DispatchQueue.main.async {
                    self.isReady = false
                }
            }
        }
    }

    private func configureAutofocus(for device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()

            if continuousAutoFocusEnabled,
               device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            } else if !continuousAutoFocusEnabled,
                      device.isFocusModeSupported(.locked) {
                device.focusMode = .locked
            }

            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }

            device.unlockForConfiguration()
        } catch {
            print("Continuous autofocus configuration failed:", error)
        }
    }

    private func makeCaptureDevice(position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        if position == .front {
            if let trueDepth = AVCaptureDevice.default(
                .builtInTrueDepthCamera,
                for: .video,
                position: .front
            ) {
                return trueDepth
            }

            return AVCaptureDevice.default(
                .builtInWideAngleCamera,
                for: .video,
                position: .front
            )
        }

        if let triple = AVCaptureDevice.default(
            .builtInTripleCamera,
            for: .video,
            position: .back
        ) {
            return triple
        }

        if let dualWide = AVCaptureDevice.default(
            .builtInDualWideCamera,
            for: .video,
            position: .back
        ) {
            return dualWide
        }

        if let dual = AVCaptureDevice.default(
            .builtInDualCamera,
            for: .video,
            position: .back
        ) {
            return dual
        }

        return AVCaptureDevice.default(
            .builtInWideAngleCamera,
            for: .video,
            position: .back
        )
    }

    private func lensPresets(for device: AVCaptureDevice) -> Set<LensPreset> {
        guard device.position == .back else {
            return [.wide]
        }

        switch device.deviceType {
        case .builtInTripleCamera:
            return Set(LensPreset.allCases)
        case .builtInDualWideCamera:
            return [.ultraWide, .wide]
        case .builtInDualCamera:
            return [.wide, .telephoto]
        default:
            return [.wide]
        }
    }

    private func displayZoomMultiplier(on device: AVCaptureDevice) -> CGFloat {
        if #available(iOS 18.0, *) {
            let multiplier = device.displayVideoZoomFactorMultiplier

            if multiplier.isFinite,
               multiplier > 0 {
                return multiplier
            }
        }

        let reference = wideReferenceZoomFactor(on: device)

        guard reference.isFinite,
              reference > 0
        else {
            return 1.0
        }

        return 1.0 / reference
    }

    private func displayZoomFactor(
        forDeviceZoomFactor deviceZoomFactor: CGFloat,
        on device: AVCaptureDevice
    ) -> CGFloat {
        deviceZoomFactor * displayZoomMultiplier(on: device)
    }

    private func deviceZoomFactor(
        forDisplayZoomFactor displayZoomFactor: CGFloat,
        on device: AVCaptureDevice
    ) -> CGFloat {
        let multiplier = displayZoomMultiplier(on: device)

        guard multiplier.isFinite,
              multiplier > 0
        else {
            return displayZoomFactor
        }

        return displayZoomFactor / multiplier
    }

    private func configureAutomaticVirtualCameraSwitching(
        for device: AVCaptureDevice
    ) {
        guard device.position == .back,
              !device.constituentDevices.isEmpty
        else {
            return
        }

        if #available(iOS 18.0, *) {
            guard device.activePrimaryConstituentDeviceSwitchingBehavior != .unsupported else {
                return
            }

            device.setPrimaryConstituentDeviceSwitchingBehavior(
                .auto,
                restrictedSwitchingBehaviorConditions: []
            )
        }
    }

    private func wideReferenceZoomFactor(on device: AVCaptureDevice) -> CGFloat {
        guard device.position == .back else {
            return max(1.0, device.minAvailableVideoZoomFactor)
        }

        let presets = lensPresets(for: device)

        if presets.contains(.wide) {
            return max(
                device.minAvailableVideoZoomFactor,
                zoomFactor(for: .wide, on: device)
            )
        }

        return max(1.0, device.minAvailableVideoZoomFactor)
    }

    private func displayPreset(
        for displayZoom: CGFloat,
        on device: AVCaptureDevice
    ) -> LensPreset {
        let presets = lensPresets(for: device)

        guard device.position == .back else {
            return .wide
        }

        let wideDisplayZoom = displayZoomFactor(
            forDeviceZoomFactor: zoomFactor(for: .wide, on: device),
            on: device
        )

        if presets.contains(.ultraWide),
           displayZoom < max(0.75, wideDisplayZoom * 0.95) {
            return .ultraWide
        }

        if presets.contains(.telephoto) {
            let teleDisplayZoom = displayZoomFactor(
                forDeviceZoomFactor: zoomFactor(for: .telephoto, on: device),
                on: device
            )

            if displayZoom >= max(1.5, teleDisplayZoom * 0.98) {
                return .telephoto
            }
        }

        return .wide
    }

    private func zoomFactor(for preset: LensPreset, on device: AVCaptureDevice) -> CGFloat {
        let switchFactors = device.virtualDeviceSwitchOverVideoZoomFactors.map {
            CGFloat(truncating: $0)
        }

        switch device.deviceType {
        case .builtInTripleCamera:
            switch preset {
            case .ultraWide:
                return device.minAvailableVideoZoomFactor
            case .wide:
                return switchFactors.first ?? device.minAvailableVideoZoomFactor
            case .telephoto:
                return switchFactors.count > 1
                    ? switchFactors[1]
                    : (switchFactors.first ?? device.minAvailableVideoZoomFactor)
            }

        case .builtInDualWideCamera:
            switch preset {
            case .ultraWide:
                return device.minAvailableVideoZoomFactor
            case .wide, .telephoto:
                return switchFactors.first ?? device.minAvailableVideoZoomFactor
            }

        case .builtInDualCamera:
            switch preset {
            case .telephoto:
                return switchFactors.first ?? min(2.0, device.maxAvailableVideoZoomFactor)
            case .ultraWide, .wide:
                return device.minAvailableVideoZoomFactor
            }

        default:
            switch preset {
            case .telephoto:
                return min(3.0, device.maxAvailableVideoZoomFactor)
            case .ultraWide, .wide:
                return device.minAvailableVideoZoomFactor
            }
        }
    }

    private func applyDefaultLens(on device: AVCaptureDevice) {
        let presets = lensPresets(for: device)
        let targetPreset: LensPreset = presets.contains(.wide) ? .wide : (presets.first ?? .wide)

        do {
            try device.lockForConfiguration()
            let factor = zoomFactor(for: targetPreset, on: device)
            device.videoZoomFactor = max(
                device.minAvailableVideoZoomFactor,
                min(factor, device.maxAvailableVideoZoomFactor)
            )
            device.unlockForConfiguration()
        } catch {
            print("Default lens configuration failed:", error)
        }
    }

    private func configurePhotoDimensions(for device: AVCaptureDevice) {
        let supported = device.activeFormat.supportedMaxPhotoDimensions

        guard let largest = supported.max(by: { lhs, rhs in
            Int64(lhs.width) * Int64(lhs.height) < Int64(rhs.width) * Int64(rhs.height)
        }) else {
            configuredPhotoDimensions = nil

            DispatchQueue.main.async {
                self.maxPhotoDescription = "Device default"
            }
            return
        }

        photoOutput.maxPhotoDimensions = largest
        configuredPhotoDimensions = largest

        DispatchQueue.main.async {
            self.maxPhotoDescription = "\(largest.width) × \(largest.height)"
        }
    }

    private func nextFlashMode(after current: AVCaptureDevice.FlashMode) -> AVCaptureDevice.FlashMode {
        switch current {
        case .off: return .auto
        case .auto: return .on
        case .on: return .off
        @unknown default: return .off
        }
    }

    private func makeMockJPEG(index: Int, lens: LensPreset) -> Data? {
        let size = CGSize(width: 1200, height: 1600)
        let renderer = UIGraphicsImageRenderer(size: size)

        let image = renderer.image { context in
            let cg = context.cgContext

            UIColor(red: 0.07, green: 0.09, blue: 0.12, alpha: 1).setFill()
            cg.fill(CGRect(origin: .zero, size: size))

            UIColor(red: 0.12, green: 0.24, blue: 0.34, alpha: 1).setFill()
            cg.fill(CGRect(x: 0, y: 0, width: size.width, height: 620))

            UIColor(red: 0.55, green: 0.42, blue: 0.28, alpha: 1).setFill()
            cg.fill(CGRect(x: 0, y: 620, width: size.width, height: 980))

            UIColor(white: 0.88, alpha: 0.55).setFill()
            let bottleRect = CGRect(x: 430, y: 360, width: 340, height: 850)
            UIBezierPath(roundedRect: bottleRect, cornerRadius: 120).fill()

            UIColor.systemYellow.setFill()
            UIBezierPath(
                roundedRect: CGRect(x: 500, y: 285, width: 200, height: 120),
                cornerRadius: 28
            ).fill()

            let title = "TetherCam MOCK"
            let titleAttributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 58, weight: .bold),
                .foregroundColor: UIColor.white
            ]
            title.draw(
                at: CGPoint(x: 54, y: 70),
                withAttributes: titleAttributes
            )

            let subtitle = "Frame \(index)   Lens \(lens.title)"
            let subtitleAttributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 32, weight: .medium),
                .foregroundColor: UIColor.white.withAlphaComponent(0.82)
            ]
            subtitle.draw(
                at: CGPoint(x: 56, y: 150),
                withAttributes: subtitleAttributes
            )
        }

        return image.jpegData(compressionQuality: 0.98)
    }

    private func applyVirtualLandscapeRotationIfNeeded(_ data: Data) -> Data {
        guard captureFraming == .virtualLandscapeRight,
              let image = UIImage(data: data)
        else {
            return data
        }

        let sourceSize = image.size
        let targetSize = CGSize(
            width: sourceSize.height,
            height: sourceSize.width
        )

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(
            size: targetSize,
            format: format
        )

        let rotated = renderer.image { context in
            let cg = context.cgContext
            cg.translateBy(x: targetSize.width, y: 0)
            cg.rotate(by: .pi / 2)

            image.draw(
                in: CGRect(
                    origin: .zero,
                    size: sourceSize
                )
            )
        }

        return rotated.jpegData(compressionQuality: 0.99) ?? data
    }

    private func normalizeOrientationIfNeeded(_ data: Data) -> Data {
        guard let image = UIImage(data: data) else {
            return data
        }

        guard image.imageOrientation != .up else {
            return data
        }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: image.size, format: format)
        let normalized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }

        return normalized.jpegData(compressionQuality: 0.99) ?? data
    }
}

extension CameraService: AVCapturePhotoCaptureDelegate {
    func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        if let error {
            print("Capture failed:", error)
            return
        }

        guard let data = photo.fileDataRepresentation() else {
            print("Could not create JPEG data.")
            return
        }

        let orientedData = normalizeOrientationIfNeeded(data)

        DispatchQueue.main.async { [weak self] in
            self?.onPhotoCaptured?(orientedData)
        }
    }
}

private enum CameraError: Error {
    case noRearCamera
    case cannotAddInput
    case cannotAddOutput
}
