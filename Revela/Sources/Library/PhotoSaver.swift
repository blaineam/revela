import Foundation
import Photos

/// Delivers developed frames to the photo library, one album per roll.
enum PhotoSaver {
    static func save(urls: [URL], toAlbum albumName: String) {
        guard !urls.isEmpty else { return }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else { return }
            fetchOrCreateAlbum(named: albumName) { album in
                PHPhotoLibrary.shared().performChanges {
                    let assetRequests = urls.compactMap {
                        PHAssetCreationRequest.creationRequestForAssetFromImage(atFileURL: $0)
                    }
                    if let album,
                       let albumChange = PHAssetCollectionChangeRequest(for: album) {
                        let placeholders = assetRequests.compactMap(\.placeholderForCreatedAsset)
                        albumChange.addAssets(placeholders as NSArray)
                    }
                }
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
