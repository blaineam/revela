import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

/// One thing the projector can throw on the sheet. A developed frame from
/// one of your rolls and a picture carried in from the library are the same
/// object as far as the lamp is concerned: a file on disk, and whether it
/// moves.
struct ProjectorSlide: Identifiable, Equatable {
    let id: UUID
    let url: URL
    let isVideo: Bool
    let caption: String

    init(id: UUID = UUID(), url: URL, isVideo: Bool, caption: String) {
        self.id = id
        self.url = url
        self.isVideo = isVideo
        self.caption = caption
    }
}

/// The system photo picker, out-of-process. It runs on its own side of the
/// fence, so the app never asks for the library — you hand it individual
/// pictures and it never sees the rest.
struct LibraryPicker: UIViewControllerRepresentable {
    /// Called with everything staged to disk, on the main actor.
    let onPicked: ([ProjectorSlide]) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()          // NO PHPhotoLibrary: no prompt
        config.filter = .any(of: [.images, .videos])
        config.selectionLimit = 0                     // as many as you like
        config.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onPicked: onPicked, dismiss: { dismiss() })
    }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        private let onPicked: ([ProjectorSlide]) -> Void
        private let dismiss: () -> Void

        init(onPicked: @escaping ([ProjectorSlide]) -> Void, dismiss: @escaping () -> Void) {
            self.onPicked = onPicked
            self.dismiss = dismiss
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            dismiss()
            guard !results.isEmpty else { return }
            Task {
                let slides = await LibraryStaging.stage(results)
                await MainActor.run { onPicked(slides) }
            }
        }
    }
}

/// Copies what the picker hands over into our own scratch directory. The
/// picker's URLs die the moment its completion returns, and the projector
/// wants to come back to a slide five minutes later — so everything gets a
/// home of its own first.
enum LibraryStaging {
    static var directory: URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ProjectorReel", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Everything staged this session goes when the projector shuts down —
    /// the carousel is not a photo library.
    static func clear() {
        try? FileManager.default.removeItem(at: directory)
    }

    static func stage(_ results: [PHPickerResult]) async -> [ProjectorSlide] {
        var slides: [ProjectorSlide] = []
        for (offset, result) in results.enumerated() {
            let provider = result.itemProvider
            let isVideo = provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier)
            let type = isVideo ? UTType.movie : UTType.image
            guard let url = await copy(provider: provider, type: type) else { continue }
            let name = provider.suggestedName ?? "From the library \(offset + 1)"
            slides.append(ProjectorSlide(url: url, isVideo: isVideo, caption: name))
        }
        return slides
    }

    private static func copy(provider: NSItemProvider, type: UTType) async -> URL? {
        guard provider.hasItemConformingToTypeIdentifier(type.identifier) else { return nil }
        return await withCheckedContinuation { continuation in
            provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { source, _ in
                // The handout is on loan — copy it before this closure ends.
                guard let source else {
                    continuation.resume(returning: nil)
                    return
                }
                let destination = directory.appendingPathComponent(
                    UUID().uuidString + "." + (source.pathExtension.isEmpty
                                               ? (type == .movie ? "mov" : "jpg")
                                               : source.pathExtension))
                do {
                    try FileManager.default.copyItem(at: source, to: destination)
                    continuation.resume(returning: destination)
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}
