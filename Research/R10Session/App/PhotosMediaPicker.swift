import Foundation
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct PhotosProviderMedia {
    let provider: NSItemProvider
    let typeIdentifier: String
    let kind: String
    let suggestedName: String?
}

struct PhotosMediaPicker: UIViewControllerRepresentable {
    let onSelection: ([PhotosProviderMedia]) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration()
        configuration.filter = .any(of: [.images, .videos])
        configuration.selectionLimit = 0
        configuration.selection = .ordered
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onSelection: onSelection)
    }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        private let onSelection: ([PhotosProviderMedia]) -> Void

        init(onSelection: @escaping ([PhotosProviderMedia]) -> Void) {
            self.onSelection = onSelection
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            let selected = results.compactMap { result -> PhotosProviderMedia? in
                let identifiers = result.itemProvider.registeredTypeIdentifiers
                let videoType = identifiers.first { identifier in
                    UTType(identifier)?.conforms(to: .movie) == true
                }
                let imageType = identifiers.first { identifier in
                    UTType(identifier)?.conforms(to: .image) == true
                }
                guard let typeIdentifier = videoType ?? imageType else { return nil }
                return PhotosProviderMedia(
                    provider: result.itemProvider,
                    typeIdentifier: typeIdentifier,
                    kind: videoType == nil ? "image" : "video",
                    suggestedName: result.itemProvider.suggestedName
                )
            }
            picker.dismiss(animated: true) { [onSelection] in
                onSelection(selected)
            }
        }
    }
}
