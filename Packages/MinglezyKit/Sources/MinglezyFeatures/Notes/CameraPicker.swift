import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Ce que l'appareil photo a pris : une photo en JPEG, ou une vidéo dans un fichier temporaire qu'il faut déplacer.
enum CameraCapture {
    case photo(Data)
    case video(URL)
}

/// L'appareil photo du système, pour une photo ou une vidéo.
struct CameraPicker: UIViewControllerRepresentable {
    let onCapture: (CameraCapture) -> Void
    @Environment(\.dismiss) private var dismiss

    /// Faux sur le simulateur et sur les appareils sans appareil photo.
    static var isAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onCapture: onCapture, dismiss: { dismiss() })
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        let available = UIImagePickerController.availableMediaTypes(for: .camera) ?? []
        picker.mediaTypes = [UTType.image.identifier, UTType.movie.identifier].filter(available.contains)
        // Sans ce réglage, une vidéo filmée ici sort en qualité moyenne, environ 480 × 360 (D147).
        picker.videoQuality = .typeHigh
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let onCapture: (CameraCapture) -> Void
        private let dismiss: () -> Void

        init(onCapture: @escaping (CameraCapture) -> Void, dismiss: @escaping () -> Void) {
            self.onCapture = onCapture
            self.dismiss = dismiss
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let url = info[.mediaURL] as? URL {
                // Le fichier appartient au sélecteur, qui le supprime en se fermant : on le copie d'abord.
                let copy = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).\(url.pathExtension)")
                if (try? FileManager.default.copyItem(at: url, to: copy)) != nil { onCapture(.video(copy)) }
            } else if let image = info[.originalImage] as? UIImage, let data = image.jpegData(compressionQuality: 0.9) {
                onCapture(.photo(data))
            }
            dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            dismiss()
        }
    }
}
