import Foundation
import Photos

/// Delivers developed frames to the photo library, one album per roll.
enum PhotoSaver {
    static func save(stills: [URL], movies: [URL] = [], toAlbum albumName: String) {
        guard !stills.isEmpty || !movies.isEmpty else { return }
        // Album management reads the library, which needs readWrite — with
        // add-only access, fetching collections is a TCC privacy violation
        // (the OS aborts the process, no exception to catch).
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
            switch status {
            case .authorized:
                fetchOrCreateAlbum(named: albumName) { album in
                    saveAssets(stills: stills, movies: movies, album: album)
                }
            case .limited:
                saveAssets(stills: stills, movies: movies, album: nil)
            default:
                return
            }
        }
    }

    private static func saveAssets(stills: [URL], movies: [URL], album: PHAssetCollection?) {
        PHPhotoLibrary.shared().performChanges {
            var assetRequests = stills.compactMap {
                PHAssetCreationRequest.creationRequestForAssetFromImage(atFileURL: $0)
            }
            assetRequests += movies.compactMap {
                PHAssetCreationRequest.creationRequestForAssetFromVideo(atFileURL: $0)
            }
            if let album,
               let albumChange = PHAssetCollectionChangeRequest(for: album) {
                let placeholders = assetRequests.compactMap(\.placeholderForCreatedAsset)
                albumChange.addAssets(placeholders as NSArray)
            }
        }
    }

    private static func fetchOrCreateAlbum(named name: String,
                                           completion: @escaping (PHAssetCollection?) -> Void) {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "title = %@", name)
        if let existing = PHAssetCollection.fetchAssetCollections(
            with: .album, subtype: .any, options: options).firstObject {
            completion(existing)
            return
        }
        var placeholder: PHObjectPlaceholder?
        PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: name)
            placeholder = request.placeholderForCreatedAssetCollection
        } completionHandler: { success, _ in
            guard success, let placeholder else {
                completion(nil)
                return
            }
            let fetched = PHAssetCollection.fetchAssetCollections(
                withLocalIdentifiers: [placeholder.localIdentifier], options: nil).firstObject
            completion(fetched)
        }
    }
}
