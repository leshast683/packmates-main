import AVFoundation
import SwiftUI
import UIKit

/// Taking a profile photo with the camera.
///
/// The avatar button has shown a camera glyph since it was written and
/// only ever opened the photo library — the Capacitor build offered a real
/// camera (its Info.plist still carries the usage string for it), and the
/// rewrite quietly dropped it.
///
/// Permission is the whole point of this file. iOS **terminates** an app
/// that touches the camera without `NSCameraUsageDescription` in its
/// Info.plist, and `UIImagePickerController` will happily get you there, so
/// the string is added alongside this. Access is requested explicitly
/// before the picker is presented rather than letting the picker trigger
/// the prompt, so a refusal lands somewhere that can explain itself
/// instead of on a black screen.
enum CameraAccess {
    enum Outcome { case granted, denied, unavailable }

    /// False on the Simulator, which has no camera — the option is hidden
    /// there rather than offered and then failing.
    static var isAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    static func request() async -> Outcome {
        guard isAvailable else { return .unavailable }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return .granted
        case .notDetermined:
            // This is the call that shows the system prompt, and the one
            // that crashes the app if the usage string is missing.
            return await AVCaptureDevice.requestAccess(for: .video) ? .granted : .denied
        case .denied, .restricted:
            return .denied
        @unknown default:
            return .denied
        }
    }
}

/// Minimal UIKit bridge — SwiftUI still has no camera capture view.
struct AvatarCameraPicker: UIViewControllerRepresentable {
    let onCapture: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraDevice = .front   // it is a profile photo
        picker.allowsEditing = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let parent: AvatarCameraPicker
        init(_ parent: AvatarCameraPicker) { self.parent = parent }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            // `.editedImage` is the crop the person actually confirmed;
            // `.originalImage` is the fallback when editing is skipped.
            let image = (info[.editedImage] as? UIImage) ?? (info[.originalImage] as? UIImage)
            if let image { parent.onCapture(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
