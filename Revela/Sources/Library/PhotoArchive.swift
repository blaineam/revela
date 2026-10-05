import Foundation
import Photos
import ImageIO
import AVFoundation
import UIKit
import CoreImage

/// The Photos library as a durable home for finished rolls.
///
/// Every developed frame that lands in the "Revela" album carries its own
/// identity — roll, stock, frame index, capture date — inside its EXIF
/// UserComment (stills) or QuickTime metadata (movies). Local files stay the
/// fast path; the album is the archive. On a new phone, "Restore from
/// Photos" reads those identities back and rebuilds every box on the shelf.
enum PhotoArchive {

    /// Whether finished rolls — developed in the camera's lab or by hand in
    /// the Lab — are delivered to the Photos library at all.
    static var saveToPhotosEnabled: Bool {
        get { UserDefaults.standard.object(forKey: "photos.save") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "photos.save") }
    }

    // MARK: - Identity

    struct FrameIdentity: Codable {
        var app = "revela"
        var v = 1
        let rollID: UUID
        let frameID: UUID
        let stockID: String
        let index: Int
        let capturedAt: Date
        let isVideo: Bool
        let honest: Bool
        let capacity: Int
        let loadedAt: Date
        let receivedAt: Date?
        /// True for a print made in the Lab (a hand-developed roll). Absent —
        /// not false — on camera rolls, so their identity bytes are exactly
        /// what they always were, and older builds simply ignore the key.
        var lab: Bool? = nil
    }

    private static var coderDates: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }

    static func identityJSON(roll: Roll, frame: Frame) -> String? {
        let identity = FrameIdentity(
            rollID: roll.id, frameID: frame.id, stockID: roll.stock.id,
            index: frame.index, capturedAt: frame.capturedAt,
            isVideo: frame.isVideo, honest: roll.honest,
            capacity: roll.capacity, loadedAt: roll.loadedAt,
            receivedAt: roll.receivedAt,
            lab: roll.handDeveloped ? true : nil)
        guard let data = try? coderDates.encode(identity) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func decodeIdentity(_ string: String) -> FrameIdentity? {
        guard string.contains("\"app\":\"revela\""),
              let data = string.data(using: .utf8) else { return nil }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return try? d.decode(FrameIdentity.self, from: data)
    }

    // MARK: - Stamping (lossless — the pixels are never re-encoded)

    /// The image with the identity in its EXIF UserComment, ready to be
    /// encoded. Prints carry their identity from the moment they're written:
    /// the encode that makes the print (develop, rotate) is the one that
    /// writes the identity, so nothing is ever re-encoded just to stamp it.
    static func stamping(_ image: CIImage, identityJSON json: String?) -> CIImage {
        guard let json else { return image }
        var props = image.properties
        var exif = props[kCGImagePropertyExifDictionary as String] as? [String: Any] ?? [:]
        exif[kCGImagePropertyExifUserComment as String] = json
        props[kCGImagePropertyExifDictionary as String] = exif
        return image.settingProperties(props)
    }

    /// Write the identity into an already-encoded still's EXIF UserComment in
    /// place, without touching the compressed image data.
    ///
    /// The file's existing metadata is copied, the UserComment set on the
    /// copy, and the whole tree handed to `CGImageDestinationCopyImageSource`
    /// as a *replacement* (merge off). Merging looks like the obvious route
    /// but ImageIO silently drops a merged exif:UserComment for HEIC (it
    /// works for JPEG) — while a full replacement round-trips for both.
    static func stamp(stillAt url: URL, identityJSON json: String) {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let type = CGImageSourceGetType(src) else { return }
        let tmp = url.deletingLastPathComponent()
            .appendingPathComponent("stamp-\(UUID().uuidString).\(url.pathExtension)")
        guard let dest = CGImageDestinationCreateWithURL(
            tmp as CFURL, type, CGImageSourceGetCount(src), nil) else { return }

        let meta = CGImageSourceCopyMetadataAtIndex(src, 0, nil)
            .flatMap { CGImageMetadataCreateMutableCopy($0) } ?? CGImageMetadataCreateMutable()
        guard let tag = CGImageMetadataTagCreate(
            kCGImageMetadataNamespaceExif, kCGImageMetadataPrefixExif,
            "UserComment" as CFString, .string, json as CFString),
              CGImageMetadataSetTagWithPath(meta, nil, "exif:UserComment" as CFString, tag)
        else { return }
        let options: [CFString: Any] = [
            kCGImageDestinationMergeMetadata: false,
            kCGImageDestinationMetadata: meta,
        ]
        if CGImageDestinationCopyImageSource(dest, src, options as CFDictionary, nil) {
            _ = try? FileManager.default.replaceItemAt(url, withItemAt: tmp)
        }
        try? FileManager.default.removeItem(at: tmp)
    }

    /// The identity stamped into the print file at `url`, read from its
    /// metadata alone (the image data isn't decoded).
    static func identity(ofStillAt url: URL) -> FrameIdentity? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any],
              let comment = exif[kCGImagePropertyExifUserComment] as? String else { return nil }
        return decodeIdentity(comment)
    }

    /// Stamps a print that has no identity yet; one that already carries a
    /// Revela identity is left exactly as it is — with one exception: a Lab
    /// print stamped (by the first backfill) with its own identity but no Lab
    /// mark gets the mark, so a restore rebuilds it as a Lab roll. Lossless
    /// either way. Returns true if the print was stamped.
    @discardableResult
    static func backfillIdentity(stillAt url: URL, identityJSON json: String) -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        if let existing = identity(ofStillAt: url) {
            guard let wanted = decodeIdentity(json), wanted.lab == true,
                  existing.lab != true, existing.frameID == wanted.frameID else { return false }
        }
        stamp(stillAt: url, identityJSON: json)
        return identity(ofStillAt: url).map { $0.lab == decodeIdentity(json)?.lab } ?? false
    }

    /// The identity as writer metadata for a developed movie.
    static func movieMetadata(identityJSON json: String) -> [AVMetadataItem] {
        let item = AVMutableMetadataItem()
        item.identifier = .commonIdentifierDescription
        item.value = json as NSString
        item.dataType = kCMMetadataBaseDataType_UTF8 as String
        return [item]
    }

    static func identity(fromImageData data: Data) -> FrameIdentity? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any],
              let comment = exif[kCGImagePropertyExifUserComment] as? String else { return nil }
        return decodeIdentity(comment)
    }

    // MARK: - Restore

    /// Scan the Revela album and rebuild any roll the app doesn't have.
    /// Returns the number of frames brought home.
    @MainActor
    static func restore(into store: RollStore,
                        progress: @escaping @MainActor (String) -> Void) async -> Int {
        let auth = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard auth == .authorized || auth == .limited else {
            progress("Photos access is off — enable it in Settings.")
            return 0
        }

        // Find the album
        let collections = PHAssetCollection.fetchAssetCollections(
            with: .album, subtype: .albumRegular, options: nil)
        var album: PHAssetCollection?
        collections.enumerateObjects { c, _, stop in
            if c.localizedTitle == "Revela" { album = c; stop.pointee = true }
        }
        guard let album else {
            progress("No Revela album in this library yet.")
            return 0
        }

        let assets = PHAsset.fetchAssets(in: album, options: nil)
        var found: [(FrameIdentity, PHAsset)] = []
        progress("Reading \(assets.count) prints…")

        for i in 0..<assets.count {
            let asset = assets.object(at: i)
            if asset.mediaType == .image {
                if let data = await imageData(for: asset),
                   let identity = identity(fromImageData: data) {
                    found.append((identity, asset))
                }
            } else if asset.mediaType == .video {
                if let identity = await videoIdentity(for: asset) {
                    found.append((identity, asset))
                }
            }
            if i % 10 == 9 { progress("Reading \(i + 1) of \(assets.count)…") }
        }

        // Group by roll; bring home whatever is missing.
        var restored = 0
        let byRoll = Dictionary(grouping: found, by: { $0.0.rollID })
        for (rollID, entries) in byRoll {
            let existing = store.rolls.first { $0.id == rollID }
            var roll = existing ?? rollShell(from: entries.map(\.0))
            for (identity, asset) in entries.sorted(by: { $0.0.index < $1.0.index }) {
                if roll.frames.contains(where: { $0.id == identity.frameID }),
                   FileManager.default.fileExists(
                    atPath: store.developedURL(roll, frame: frame(from: identity)).path) {
                    continue
                }
                let newFrame = frame(from: identity)
                let dest = store.developedURL(roll, frame: newFrame)
                try? FileManager.default.createDirectory(
                    at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                guard await writeOriginal(of: asset, to: dest) else { continue }
                if !roll.frames.contains(where: { $0.id == newFrame.id }) {
                    var f = newFrame
                    f.assetID = asset.localIdentifier
                    roll.frames.append(f)
                    roll.frames.sort { $0.index < $1.index }
                }
                restored += 1
            }
            if !roll.frames.isEmpty {
                store.adopt(roll)
            }
        }
        progress(restored == 0
                 ? "Everything was already on the shelf."
                 : "\(restored) frames back in their boxes.")
        return restored
    }

    static func rollShell(from identities: [FrameIdentity]) -> Roll {
        let first = identities.min(by: { $0.index < $1.index })!
        var roll = Roll(id: first.rollID, stockID: first.stockID,
                        capacity: first.capacity, honest: first.honest,
                        audioMode: .silent, service: .rush,
                        loadedAt: first.loadedAt, status: .developed,
                        frames: [])
        roll.opened = true
        roll.receivedAt = first.receivedAt ?? first.capturedAt
        // Any one Lab print is enough: a roll is either all darkroom or none.
        roll.handDeveloped = identities.contains { $0.lab == true }
        return roll
    }

    static func frame(from identity: FrameIdentity) -> Frame {
        Frame(id: identity.frameID, index: identity.index,
              capturedAt: identity.capturedAt, isRaw: false,
              isVideo: identity.isVideo)
    }

    private static func imageData(for asset: PHAsset) async -> Data? {
        await withCheckedContinuation { cont in
            let options = PHImageRequestOptions()
            options.isNetworkAccessAllowed = true
            options.version = .current
            PHImageManager.default().requestImageDataAndOrientation(
                for: asset, options: options) { data, _, _, _ in
                cont.resume(returning: data)
            }
        }
    }

    private static func videoIdentity(for asset: PHAsset) async -> FrameIdentity? {
        let avAsset: AVAsset? = await withCheckedContinuation { cont in
            let options = PHVideoRequestOptions()
            options.isNetworkAccessAllowed = true
            options.version = .current
            PHImageManager.default().requestAVAsset(
                forVideo: asset, options: options) { avAsset, _, _ in
                cont.resume(returning: avAsset)
            }
        }
        guard let avAsset,
              let items = try? await avAsset.load(.metadata) else { return nil }
        for item in items {
            if let s = try? await item.load(.stringValue),
               let identity = decodeIdentity(s) {
                return identity
            }
        }
        return nil
    }

    /// Copy the asset's original bytes to a local file.
    private static func writeOriginal(of asset: PHAsset, to url: URL) async -> Bool {
        guard let resource = PHAssetResource.assetResources(for: asset)
            .first(where: { $0.type == .photo || $0.type == .video })
            ?? PHAssetResource.assetResources(for: asset).first else { return false }
        try? FileManager.default.removeItem(at: url)
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = true
        return await withCheckedContinuation { cont in
            PHAssetResourceManager.default().writeData(
                for: resource, toFile: url, options: options) { error in
                cont.resume(returning: error == nil)
            }
        }
    }
}
