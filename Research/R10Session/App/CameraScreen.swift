import SwiftUI
import Foundation
import UIKit
import UniformTypeIdentifiers

private enum AppSheet: String, Identifiable {
    case gallery
    case settings
    case photos

    var id: String { rawValue }
}

struct CameraScreen: View {
    @Environment(\.plSessionVisible) private var plVisible
    @Environment(\.scenePhase) private var scenePhase
    private var shouldRunCamera: Bool { plVisible && scenePhase == .active }
    @StateObject private var camera = CameraService()
    @StateObject private var transfer = TransferClient()
    @State private var fileTransfer = FileTransferClient()

    @AppStorage("receiverHost")
    private var receiverHost = ""

    @AppStorage("autoDiscoverReceiver")
    private var autoDiscoverReceiver = true

    @AppStorage("showCameraGrid")
    private var showCameraGrid = true

    @AppStorage("continuousAutoFocus")
    private var continuousAutoFocus = true

    @AppStorage("lockTelephotoAt3x")
    private var lockTelephotoAt3x = false

    @AppStorage("landscapeCaptureEnabled")
    private var landscapeCaptureEnabled = false

    @State private var activeSheet: AppSheet?
    @State private var lastPhotoData: Data?
    @State private var shutterFlash = false
    @State private var pinchStartZoom: CGFloat = 1.0
    @State private var pinchGestureActive = false
    @State private var lastPinchZoomSent: CGFloat = 1.0

    @State private var importSelectionSnapshot: [PhotosProviderMedia] = []
    @State private var importBatchId = ""
    @State private var importBatchStamp = ""
    @State private var failedImportIndices: [Int] = []
    @State private var failedTransferIndices: [Int] = []
    @State private var stagedTransferFiles: [Int: TransferFile] = [:]
    @State private var isImporting = false
    @State private var importAttemptCurrent = 0
    @State private var importAttemptTotal = 0
    @State private var importSummaryText: String?

    private var hasFailedImports: Bool {
        !failedImportIndices.isEmpty || !failedTransferIndices.isEmpty
    }

    private var shouldShowSettingsButton: Bool {
        importSummaryText?.localizedCaseInsensitiveContains("receiver is not configured") == true
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                connectionIndicator
                preview
                cameraToolbar
                captureControls
            }

            if isImporting || importSummaryText != nil {
                importStatusOverlay
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .gallery:
                gallerySheet
            case .settings:
                ReceiverSettingsView(
                    receiverHost: $receiverHost,
                    transfer: transfer,
                    camera: camera
                )
                .presentationDetents([.medium, .large])
            case .photos:
                PhotosMediaPicker { selected in
                    activeSheet = nil
                    Task {
                        await beginLibraryImport(selected)
                    }
                }
            }
        }
        .onAppear {
            camera.onPhotoCaptured = { data in
                lastPhotoData = data
                shutterFlash = true

                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    shutterFlash = false
                }

                Task {
                    #if targetEnvironment(simulator)
                    await transfer.sendJPEG(data, host: "mock")
                    #else
                    if receiverHost.isEmpty {
                        activeSheet = .settings
                    } else {
                        await transfer.sendJPEG(data, host: receiverHost)
                    }
                    #endif
                }
            }

            if shouldRunCamera { camera.start() }
            camera.setTelephotoLock(lockTelephotoAt3x)
            cleanupAbandonedTransferMedia()
            camera.setContinuousAutoFocus(continuousAutoFocus)
            camera.setCaptureFraming(
                landscapeCaptureEnabled
                    ? .virtualLandscapeRight
                    : .portrait
            )
        }
        .onChange(of: continuousAutoFocus) { enabled in
            camera.setContinuousAutoFocus(enabled)
        }
        .onChange(of: landscapeCaptureEnabled) { enabled in
            camera.setCaptureFraming(
                enabled
                    ? .virtualLandscapeRight
                    : .portrait
            )
        }
        .onChange(of: lockTelephotoAt3x) { enabled in
            camera.setTelephotoLock(enabled)
        }
        .onChange(of: shouldRunCamera) { _, enabled in
            if enabled { camera.start() } else { camera.stop() }
        }
        .onDisappear {
            camera.stop()
        }
        .task(id: connectionTaskKey) {
            await maintainReceiverConnection()
        }
    }

    private var connectionTaskKey: String {
        "\(receiverHost)|\(autoDiscoverReceiver)"
    }

    @MainActor
    private func maintainReceiverConnection() async {
        #if targetEnvironment(simulator)
        _ = await transfer.checkConnection(host: "mock")
        #else
        while !Task.isCancelled {
            if !receiverHost.isEmpty {
                let connected = await transfer.checkConnection(
                    host: receiverHost,
                    showProgress: !transfer.state.isConnected
                )

                if connected {
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                    continue
                }
            }

            if autoDiscoverReceiver {
                let receivers = await transfer.discoverReceivers(
                    lastKnownHost: receiverHost
                )

                if let best = receivers.first {
                    if receiverHost != best.host {
                        receiverHost = best.host
                        return
                    }

                    _ = await transfer.checkConnection(
                        host: best.host,
                        showProgress: false
                    )

                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                    continue
                }
            }

            try? await Task.sleep(nanoseconds: 5_000_000_000)
        }
        #endif
    }

    private var connectionIndicator: some View {
        HStack {
            Spacer()

            Button {
                activeSheet = .settings
            } label: {
                Circle()
                    .fill(transfer.state.isConnected ? Color.green : Color.orange)
                    .frame(width: 10, height: 10)
                    .shadow(
                        color: transfer.state.isConnected
                            ? Color.green.opacity(0.65)
                            : Color.orange.opacity(0.35),
                        radius: 7
                    )
                    .frame(width: 34, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Connection settings")
        }
        .padding(.horizontal, 12)
        .background(Color.black)
    }

    private var preview: some View {
        GeometryReader { geometry in
            let landscapeSize = landscapePreviewSize(
                in: geometry.size
            )

            ZStack {
                Color.black

                previewCameraContent
                    .frame(
                        width: landscapeCaptureEnabled
                            ? landscapeSize.width
                            : geometry.size.width,
                        height: landscapeCaptureEnabled
                            ? landscapeSize.height
                            : geometry.size.height
                    )
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: landscapeCaptureEnabled
                                ? 14
                                : 0
                        )
                    )
                    .overlay {
                        if landscapeCaptureEnabled {
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(
                                    Color.white.opacity(0.28),
                                    lineWidth: 1
                                )
                        }
                    }

                if landscapeCaptureEnabled {
                    VStack {
                        HStack(spacing: 6) {
                            Image(systemName: "rectangle.landscape")
                            Text("VIRTUAL LANDSCAPE")
                        }
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(
                            Color.black.opacity(0.58),
                            in: Capsule()
                        )

                        Spacer()
                    }
                    .frame(
                        width: landscapeSize.width,
                        height: landscapeSize.height
                    )
                    .padding(.top, 8)
                    .allowsHitTesting(false)
                }

                if camera.permissionDenied {
                    VStack(spacing: 12) {
                        Image(systemName: "camera.fill")
                            .font(.largeTitle)

                        Text("Camera permission is required")
                            .font(.headline)

                        Text("Enable Camera access for TetherCam in iOS Settings.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(24)
                    .background(
                        .ultraThinMaterial,
                        in: RoundedRectangle(cornerRadius: 18)
                    )
                    .padding(24)
                }

                Color.white
                    .opacity(shutterFlash ? 0.72 : 0)
                    .allowsHitTesting(false)
                    .animation(
                        .easeOut(duration: 0.12),
                        value: shutterFlash
                    )
            }
            .frame(
                width: geometry.size.width,
                height: geometry.size.height
            )
        }
        .simultaneousGesture(
            MagnificationGesture()
                .onChanged { scale in
                    if !pinchGestureActive {
                        pinchStartZoom = camera.displayZoom
                        pinchGestureActive = true
                    }

                    let targetZoom = pinchStartZoom * scale

                    if abs(targetZoom - lastPinchZoomSent) >= 0.015 {
                        lastPinchZoomSent = targetZoom
                        camera.setDisplayZoom(targetZoom)
                    }
                }
                .onEnded { _ in
                    pinchStartZoom = camera.displayZoom
                    lastPinchZoomSent = camera.displayZoom
                    pinchGestureActive = false
                }
        )
    }

    private var previewCameraContent: some View {
        Group {
            if CameraService.isSimulator {
                mockPreview
            } else {
                CameraPreview(
                    session: camera.session,
                    forcedOrientation: landscapeCaptureEnabled
                        ? .landscapeRight
                        : nil,
                    onFocus: { point in
                        camera.focus(at: point)
                    },
                    onOrientationChanged: { orientation in
                        camera.setVideoOrientation(orientation)
                    }
                )
            }
        }
        .overlay {
            if showCameraGrid {
                gridOverlay
            }
        }
        .clipped()
    }

    private func landscapePreviewSize(
        in available: CGSize
    ) -> CGSize {
        let targetAspect: CGFloat = 4.0 / 3.0
        let widthFromHeight =
            available.height *
            targetAspect

        if widthFromHeight <= available.width {
            return CGSize(
                width: widthFromHeight,
                height: available.height
            )
        }

        return CGSize(
            width: available.width,
            height: available.width / targetAspect
        )
    }

    private var mockPreview: some View {
        GeometryReader { geometry in
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.08, green: 0.19, blue: 0.29),
                        Color(red: 0.19, green: 0.23, blue: 0.26)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                Rectangle()
                    .fill(Color(red: 0.48, green: 0.35, blue: 0.22))
                    .frame(height: geometry.size.height * 0.36)
                    .frame(maxHeight: .infinity, alignment: .bottom)

                VStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: 26)
                        .fill(Color.yellow)
                        .frame(width: 62, height: 44)

                    RoundedRectangle(cornerRadius: 64)
                        .fill(Color.white.opacity(0.46))
                        .overlay(
                            RoundedRectangle(cornerRadius: 64)
                                .stroke(Color.white.opacity(0.52), lineWidth: 2)
                        )
                        .frame(width: 122, height: 300)
                }
                .offset(y: 36)
            }
        }
    }

    private var cameraToolbar: some View {
        HStack(spacing: 10) {
            Button {
                camera.cycleFlashMode()
            } label: {
                Image(systemName: camera.flashIconName)
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 46, height: 46)
                    .background(Color.white.opacity(0.09), in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(camera.usingFrontCamera)

            lensButton(.ultraWide)
            lensButton(.wide)
            lensButton(.telephoto)

            Button {
                landscapeCaptureEnabled.toggle()
            } label: {
                Image(
                    systemName: landscapeCaptureEnabled
                        ? "rectangle.landscape"
                        : "rectangle.portrait"
                )
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(
                    landscapeCaptureEnabled
                        ? Color.yellow
                        : Color.white
                )
                .frame(width: 46, height: 46)
                .background(
                    Color.white.opacity(0.09),
                    in: Circle()
                )
                .overlay {
                    if landscapeCaptureEnabled {
                        Circle()
                            .stroke(
                                Color.yellow.opacity(0.48),
                                lineWidth: 2
                            )
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                landscapeCaptureEnabled
                    ? "Use portrait capture"
                    : "Rotate the camera pipeline to landscape while keeping the phone upright"
            )

            Button {
                camera.switchCamera()
            } label: {
                Image(systemName: "camera.rotate.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 46, height: 46)
                    .background(Color.white.opacity(0.09), in: Circle())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 7)
        .padding(.bottom, 4)
        .background(Color.black)
    }

    private var captureControls: some View {
        HStack {
            HStack(spacing: 8) {
                Button {
                    activeSheet = .gallery
                } label: {
                    Group {
                        if let lastPhotoData,
                           let image = UIImage(data: lastPhotoData) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                        } else {
                            Color.gray.opacity(0.22)
                                .overlay(Image(systemName: "photo"))
                        }
                    }
                    .frame(width: 54, height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: 11))
                    .overlay(
                        RoundedRectangle(cornerRadius: 11)
                            .stroke(Color.white.opacity(0.12))
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Gallery")

                Button {
                    guard !isImporting else { return }
                    importSummaryText = nil
                    failedImportIndices = []
                    activeSheet = .photos
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: "photo.stack.fill")
                            .font(.system(size: 18, weight: .semibold))

                        Text("Import")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(Color.white)
                    .frame(width: 48, height: 54)
                    .background(
                        Color.white.opacity(0.09),
                        in: RoundedRectangle(cornerRadius: 12)
                    )
                }
                .buttonStyle(.plain)
                .disabled(isImporting)
                .accessibilityLabel("Import photos from library")
            }
            .frame(width: 110, alignment: .leading)

            Spacer()

            Button {
                camera.capturePhoto()
            } label: {
                ZStack {
                    Circle()
                        .stroke(Color.white, lineWidth: 4)
                        .frame(width: 78, height: 78)

                    Circle()
                        .fill(Color.white)
                        .frame(width: 66, height: 66)
                }
            }
            .buttonStyle(.plain)
            .disabled(!camera.isReady || isImporting)
            .accessibilityLabel("Take photo")

            Spacer()

            HStack {
                Spacer()

                Button {
                    activeSheet = .settings
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .frame(width: 50, height: 50)
                        .background(
                            Color.white.opacity(0.09),
                            in: RoundedRectangle(cornerRadius: 15)
                        )
                }
                .buttonStyle(.plain)
                .frame(width: 58)
                .accessibilityLabel("Settings")
            }
            .frame(width: 110, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .background(Color.black)
    }

    @MainActor
    private func beginLibraryImport(
        _ items: [PhotosProviderMedia]
    ) async {
        guard !items.isEmpty else { return }

        importSelectionSnapshot = items
        importBatchId = UUID().uuidString.lowercased()
        importBatchStamp = Self.importFileStamp()
        failedImportIndices = []
        failedTransferIndices = []
        importSummaryText = nil

        #if !targetEnvironment(simulator)
        guard !receiverHost.isEmpty else {
            failedImportIndices = Array(items.indices)
            importAttemptCurrent = 0
            importAttemptTotal = items.count
            importSummaryText =
                "Windows receiver is not configured. Open Settings, connect to Windows, then retry the selected photos."
            return
        }
        #endif

        let mediaItems = items.enumerated().map { index, item in
            PreflightItem(
                id: "photo-\(index)",
                name: item.suggestedName ?? "PHOTO_\(index + 1)",
                kind: item.kind,
                size: nil
            )
        }

        guard let action = await transfer.preflight(
            source: "photos",
            items: mediaItems,
            host: receiverHost
        ) else {
            importSummaryText = "Windows could not preflight this batch. Nothing was sent."
            return
        }

        if action == .transferAll {
            await runTransferMediaImport(indices: Array(items.indices))
            return
        }

        if action == .cancelled || action == .transferRequired {
            importSummaryText = "Videos require TetherTransfer. Nothing was sent."
            return
        }

        let imageIndices = mediaItems.enumerated().compactMap { $0.element.kind == "image" ? $0.offset : nil }
        if action == .photosOnly || imageIndices.count != items.count {
            await runLibraryImport(indices: imageIndices)
            importSummaryText = "Photos were imported. Videos were not sent."
            return
        }

        await runLibraryImport(
            indices: Array(items.indices)
        )

    }

    @MainActor
    private func runTransferMediaImport(indices: [Int]) async {
        guard !receiverHost.isEmpty else { return }
        isImporting = true
        importAttemptCurrent = 0
        importAttemptTotal = indices.count
        var failures: [Int] = []
        var firstFailureMessage: String?
        for index in indices {
            guard importSelectionSnapshot.indices.contains(index) else { continue }
            let item = importSelectionSnapshot[index]
            let displayName = item.suggestedName ?? item.typeIdentifier
            do {
                let stagedFile: TransferFile
                if let existing = stagedTransferFiles[index], FileManager.default.fileExists(atPath: existing.url.path) {
                    stagedFile = existing
                } else {
                    stagedFile = try await materializeTransferMedia(item)
                    stagedTransferFiles[index] = stagedFile
                }
                print("QUEUE_INSERTED \(stagedFile.fileName) size=\(stagedFile.size)")
                do {
                    try await fileTransfer.upload(file: stagedFile, host: receiverHost) { _, _ in }
                } catch {
                    let nsError = error as NSError
                    print("UPLOAD_FAILED domain=\(nsError.domain) code=\(nsError.code) description=\(nsError.localizedDescription)")
                    throw error
                }
                try? FileManager.default.removeItem(at: stagedFile.url)
                stagedTransferFiles[index] = nil
                print("STAGED_FILE_CLEANED success \(stagedFile.fileName)")
            } catch {
                failures.append(index)
                let nsError = error as NSError
                print("STAGED_FILE_RETAINED_FOR_RETRY index=\(index) domain=\(nsError.domain) code=\(nsError.code) error=\(nsError.localizedDescription)")
                firstFailureMessage = firstFailureMessage ?? "\(displayName) failed (\(nsError.domain) \(nsError.code)): \(nsError.localizedDescription)"
            }
            importAttemptCurrent += 1
        }
        failedTransferIndices = failures
        isImporting = false
        importSummaryText = failures.isEmpty
            ? "Transferred selected media."
            : "\(firstFailureMessage ?? "Transfer failed for selected media.") The staged file was retained for retry."
    }

    private func materializeTransferMedia(_ item: PhotosProviderMedia) async throws -> TransferFile {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            throw photosProviderError(code: 1, stage: "STAGE_COPY_FAILED", detail: "App cache directory is unavailable")
        }
        let directory = caches.appendingPathComponent("TetherTransferMedia", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            throw photosProviderError(code: 1, stage: "STAGE_COPY_FAILED", detail: error.localizedDescription)
        }

        let safeSuggestedName = (item.suggestedName ?? "MEDIA")
            .components(separatedBy: CharacterSet(charactersIn: "/\\:"))
            .last ?? "MEDIA"
        let suggestedURL = URL(fileURLWithPath: safeSuggestedName)
        let baseName = suggestedURL.deletingPathExtension().lastPathComponent
        let suggestedExtension = suggestedURL.pathExtension
        print("PHOTOS_PROVIDER_BEGIN kind=\(item.kind) type=\(item.typeIdentifier) name=\(safeSuggestedName)")

        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<TransferFile, Error>) in
            item.provider.loadFileRepresentation(forTypeIdentifier: item.typeIdentifier) { temporaryURL, providerError in
                if let providerError {
                    let nsError = providerError as NSError
                    print("PICKER_PROVIDER_FAILED domain=\(nsError.domain) code=\(nsError.code) description=\(nsError.localizedDescription)")
                    continuation.resume(throwing: providerError)
                    return
                }
                guard let temporaryURL, temporaryURL.isFileURL,
                      FileManager.default.fileExists(atPath: temporaryURL.path) else {
                    continuation.resume(throwing: self.photosProviderError(code: 2, stage: "PROVIDER_FILE_MISSING", detail: "Provider returned no temporary file"))
                    return
                }

                var finalURL: URL?
                do {
                    let sourceValues = try temporaryURL.resourceValues(forKeys: [.isRegularFileKey])
                    guard sourceValues.isRegularFile == true else {
                        throw self.photosProviderError(code: 2, stage: "PROVIDER_FILE_MISSING", detail: "Provider item is not a regular file")
                    }
                    let sourceExtension = temporaryURL.pathExtension
                    let typeExtension = UTType(item.typeIdentifier)?.preferredFilenameExtension ?? ""
                    let fileExtension = sourceExtension.isEmpty
                        ? (suggestedExtension.isEmpty ? typeExtension : suggestedExtension)
                        : sourceExtension
                    let uniqueName = "\(baseName.isEmpty ? "MEDIA" : baseName)_\(UUID().uuidString)"
                    let finalName = fileExtension.isEmpty ? uniqueName : "\(uniqueName).\(fileExtension)"
                    let destination = directory.appendingPathComponent(finalName)
                    finalURL = destination
                    do {
                        try FileManager.default.copyItem(at: temporaryURL, to: destination)
                    } catch {
                        throw self.photosProviderError(code: 3, stage: "STAGE_COPY_FAILED", detail: error.localizedDescription)
                    }
                    let values = try destination.resourceValues(forKeys: [.isRegularFileKey, .isReadableKey, .fileSizeKey])
                    guard values.isRegularFile == true, values.isReadable == true,
                          Int64(values.fileSize ?? 0) > 0 else {
                        throw self.photosProviderError(code: 4, stage: "STAGED_SIZE_ZERO", detail: "Staged provider file is unreadable or empty")
                    }
                    let stagedFile = try TransferFile(url: destination, fileName: finalName, isAppOwned: true)
                    print("PHOTOS_FILE_CREATED \(finalName) size=\(stagedFile.size)")
                    continuation.resume(returning: stagedFile)
                } catch {
                    if let finalURL { try? FileManager.default.removeItem(at: finalURL) }
                    let nsError = error as NSError
                    print("PHOTOS_MATERIALIZATION_FAILED domain=\(nsError.domain) code=\(nsError.code) description=\(nsError.localizedDescription)")
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func photosProviderError(code: Int, stage: String, detail: String) -> NSError {
        NSError(domain: "TetherCam.PhotosProvider", code: code,
                userInfo: [NSLocalizedDescriptionKey: "\(stage): \(detail)"])
    }

    private func loadSelectedImage(_ item: PhotosProviderMedia) async throws -> UIImage {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<UIImage, Error>) in
            item.provider.loadObject(ofClass: UIImage.self) { object, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let image = object as? UIImage {
                    continuation.resume(returning: image)
                } else {
                    continuation.resume(throwing: self.photosProviderError(code: 5, stage: "PICKER_PROVIDER_FAILED", detail: "Selected image could not be decoded"))
                }
            }
        }
    }

    private func cleanupAbandonedTransferMedia() {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return }
        let directory = caches.appendingPathComponent("TetherTransferMedia", isDirectory: true)
        guard let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        let cutoff = Date().addingTimeInterval(-24 * 60 * 60)
        for file in files {
            let date = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date.distantFuture
            if date < cutoff { try? FileManager.default.removeItem(at: file) }
        }
    }

    @MainActor
    private func retryFailedLibraryImports() async {
        if !failedTransferIndices.isEmpty {
            let indices = failedTransferIndices
            failedTransferIndices = []
            await runTransferMediaImport(indices: indices)
            return
        }
        let indices = failedImportIndices

        guard !indices.isEmpty,
              !importSelectionSnapshot.isEmpty,
              !importBatchId.isEmpty
        else {
            return
        }

        #if !targetEnvironment(simulator)
        guard !receiverHost.isEmpty else {
            importSummaryText =
                "Connect to the Windows receiver in Settings before retrying."
            return
        }
        #endif

        importSummaryText = nil
        await runLibraryImport(indices: indices)
    }

    @MainActor
    private func runLibraryImport(
        indices: [Int]
    ) async {
        guard !indices.isEmpty else { return }

        isImporting = true
        importAttemptCurrent = 0
        importAttemptTotal = indices.count

        var nextFailures: [Int] = []

        for index in indices {
            guard importSelectionSnapshot.indices.contains(index) else {
                nextFailures.append(index)
                importAttemptCurrent += 1
                continue
            }

            let pickerItem = importSelectionSnapshot[index]
            let displayIndex = index + 1
            let totalCount = importSelectionSnapshot.count

            do {
                let image = try await loadSelectedImage(pickerItem)
                guard let jpegData = image.jpegData(
                    compressionQuality: 0.98
                ) else {
                    nextFailures.append(index)
                    importAttemptCurrent += 1
                    continue
                }

                #if targetEnvironment(simulator)
                let host = "mock"
                #else
                let host = receiverHost
                #endif

                let success = await transfer.sendJPEG(
                    jpegData,
                    host: host,
                    fileName: importFileName(
                        index: displayIndex,
                        count: totalCount
                    ),
                    importBatchId: importBatchId,
                    importIndex: displayIndex,
                    importCount: totalCount
                )

                if success {
                    lastPhotoData = jpegData
                } else {
                    nextFailures.append(index)
                }
            } catch {
                nextFailures.append(index)
            }

            importAttemptCurrent += 1
        }

        failedImportIndices = nextFailures
        isImporting = false

        let totalCount = importSelectionSnapshot.count
        let failedCount = nextFailures.count
        let succeededCount = totalCount - failedCount

        if failedCount == 0 {
            importSummaryText =
                "Imported \(totalCount) photos in your numbered selection order."
        } else {
            importSummaryText =
                "Imported \(succeededCount) of \(totalCount) photos. \(failedCount) failed and can be retried."
        }
    }

    private func importFileName(
        index: Int,
        count: Int
    ) -> String {
        String(
            format: "IMPORT_%@_%03d_of_%03d.jpg",
            importBatchStamp,
            index,
            count
        )
    }

    private static func importFileStamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd_HHmmss_SSS"
        return formatter.string(from: Date())
    }

    private var importStatusOverlay: some View {
        ZStack {
            Color.black.opacity(0.58)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                Image(systemName: isImporting
                    ? "arrow.up.circle.fill"
                    : (hasFailedImports
                        ? "checkmark.circle.fill"
                        : "exclamationmark.triangle.fill"))
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(
                        isImporting
                            ? Color.blue
                            : (hasFailedImports
                                ? Color.green
                                : Color.orange)
                    )

                if isImporting {
                    Text("Importing photos")
                        .font(.headline)

                    Text(
                        "\(importAttemptCurrent) / \(importAttemptTotal)"
                    )
                    .font(.title3.monospacedDigit().weight(.semibold))

                    ProgressView(
                        value: Double(importAttemptCurrent),
                        total: Double(max(importAttemptTotal, 1))
                    )
                    .frame(width: 230)
                } else if let importSummaryText {
                    Text("Photo import")
                        .font(.headline)

                    Text(importSummaryText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    if hasFailedImports {
                        Button("Retry failed") {
                            Task {
                                await retryFailedLibraryImports()
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }

                    if shouldShowSettingsButton {
                        Button("Open Settings") {
                            self.importSummaryText = nil
                            activeSheet = .settings
                        }
                        .buttonStyle(.bordered)
                    }

                    Button("Done") {
                        self.importSummaryText = nil
                        failedImportIndices = []
                        failedTransferIndices = []
                        for file in stagedTransferFiles.values {
                            try? FileManager.default.removeItem(at: file.url)
                        }
                        stagedTransferFiles = [:]
                        importSelectionSnapshot = []
                        importBatchId = ""
                        importBatchStamp = ""
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
            }
            .padding(24)
            .frame(maxWidth: 310)
            .background(
                .ultraThinMaterial,
                in: RoundedRectangle(cornerRadius: 22)
            )
            .padding(24)
        }
    }

    private var gridOverlay: some View {
        GeometryReader { geometry in
            Path { path in
                let w = geometry.size.width
                let h = geometry.size.height

                for fraction in [1.0 / 3.0, 2.0 / 3.0] {
                    path.move(to: CGPoint(x: w * fraction, y: 0))
                    path.addLine(to: CGPoint(x: w * fraction, y: h))

                    path.move(to: CGPoint(x: 0, y: h * fraction))
                    path.addLine(to: CGPoint(x: w, y: h * fraction))
                }
            }
            .stroke(Color.white.opacity(0.24), lineWidth: 0.7)
        }
        .allowsHitTesting(false)
    }

    private func lensButton(_ preset: LensPreset) -> some View {
        let available = camera.isLensAvailable(preset)

        return Button {
            camera.selectLens(preset)
        } label: {
            Text(preset.title)
                .font(.caption.weight(.bold))
                .foregroundStyle(
                    camera.selectedLens == preset
                        ? Color.yellow
                        : (available ? Color.white : Color.gray)
                )
                .frame(width: 46, height: 46)
                .background(
                    Circle()
                        .fill(Color.white.opacity(available ? 0.09 : 0.03))
                )
                .overlay {
                    if camera.selectedLens == preset {
                        Circle()
                            .stroke(Color.yellow.opacity(0.48), lineWidth: 2)
                    }
                }
        }
        .buttonStyle(.plain)
        .disabled(!available)
        .opacity(available ? 1 : 0.38)
    }

    private var gallerySheet: some View {
        NavigationStack {
            VStack(spacing: 18) {
                if let lastPhotoData,
                   let image = UIImage(data: lastPhotoData) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        .padding()
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "photo")
                            .font(.system(size: 42))
                            .foregroundStyle(.secondary)

                        Text("No photo yet")
                            .font(.headline)

                        Text("Take a photo to preview it here.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding()
                }

                Text("TetherCam keeps the latest local preview here. Photos are transferred to the active Windows session when connected.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
            .navigationTitle("Gallery")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
