import Foundation
import Photos

/// Delivers developed frames to the photo library, one album per roll.
enum PhotoSaver {
    static func save(stills: [URL], movies: [URL] = [],
                     toAlbum albumName: String,
                     completion: @escaping ([String]) -> Void = { _ in }) {
        guard !stills.isEmpty || !movies.isEmpty else { completion([]); return }
        // Album management reads the library, which needs readWrite — with
        // add-only access, fetching collections is a TCC privacy violation
        // (the OS aborts the process, no exception to catch).
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
            switch status {
            case .authorized:
                fetchOrCreateAlbum(named: albumName) { album in
                    saveAssets(stills: stills, movies: movies, album: album, completion: completion)
                }
            case .limited:
                saveAssets(stills: stills, movies: movies, album: nil, completion: completion)
            default:
                completion([])
                return
            }
        }
    }

    private static func saveAssets(stills: [URL], movies: [URL],
                                   album: PHAssetCollection?,
                                   completion: @escaping ([String]) -> Void) {
        var identifiers: [String] = []
        PHPhotoLibrary.shared().performChanges {
            var assetRequests = stills.compactMap {
                PHAssetCreationRequest.creationRequestForAssetFromImage(atFileURL: $0)
            }
            assetRequests += movies.compactMap {
                PHAssetCreationRequest.creationRequestForAssetFromVideo(atFileURL: $0)
            }
            let placeholders = assetRequests.compactMap(\.placeholderForCreatedAsset)
            identifiers = placeholders.map(\.localIdentifier)
            if let album,
               let albumChange = PHAssetCollectionChangeRequest(for: album) {
                albumChange.addAssets(placeholders as NSArray)
            }
        } completionHandler: { success, _ in
            DispatchQueue.main.async { completion(success ? identifiers : []) }
        }
    }

    /// Delete assets from the user's library (the system asks them first).
    static func deleteFromLibrary(assetIDs: [String]) {
        let ids = assetIDs.filter { !$0.isEmpty }
        guard !ids.isEmpty else { return }
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        guard assets.count > 0 else { return }
        PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(assets)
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
